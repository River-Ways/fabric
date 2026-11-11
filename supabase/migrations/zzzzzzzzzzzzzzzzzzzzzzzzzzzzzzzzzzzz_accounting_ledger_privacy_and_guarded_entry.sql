-- The chart of accounts and general ledger are finance-authority data.
-- Ordinary members must not create accounts, inspect ledger balances or post
-- journal entries through direct Data API access.

DO $drop_ledger_policies$
DECLARE v_policy RECORD;
BEGIN
  FOR v_policy IN
    SELECT tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('accounts','journal_entries','journal_lines')
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', v_policy.policyname, v_policy.tablename);
  END LOOP;
END
$drop_ledger_policies$;

ALTER TABLE public.accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_lines ENABLE ROW LEVEL SECURITY;

CREATE POLICY accounts_select_finance_team
  ON public.accounts FOR SELECT
  USING (public.can_access_finance(business_id));
CREATE POLICY journal_entries_select_finance_team
  ON public.journal_entries FOR SELECT
  USING (public.can_access_finance(business_id));
CREATE POLICY journal_lines_select_finance_team
  ON public.journal_lines FOR SELECT
  USING (public.can_access_finance(business_id));

REVOKE INSERT, UPDATE, DELETE ON public.accounts FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.journal_entries FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.journal_lines FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.accounts TO authenticated;
GRANT SELECT ON public.journal_entries TO authenticated;
GRANT SELECT ON public.journal_lines TO authenticated;

ALTER TABLE public.finance_record_actions
  DROP CONSTRAINT IF EXISTS finance_record_actions_record_type_check;
ALTER TABLE public.finance_record_actions
  ADD CONSTRAINT finance_record_actions_record_type_check
  CHECK (record_type IN ('bank_account','vat_record','wht_record','debtor','creditor','chart_account','journal_entry'));

CREATE OR REPLACE FUNCTION public.create_chart_account(
  p_business_id UUID,
  p_code TEXT,
  p_name TEXT,
  p_type TEXT,
  p_opening_balance NUMERIC
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_account public.accounts%ROWTYPE;
BEGIN
  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND s.role IN ('owner','admin','manager')
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Finance access is required to create chart-of-accounts entries'
      USING ERRCODE = '42501';
  END IF;
  IF length(btrim(COALESCE(p_code,''))) NOT BETWEEN 2 AND 24
     OR btrim(p_code) !~ '^[A-Za-z0-9._-]+$'
     OR length(btrim(COALESCE(p_name,''))) NOT BETWEEN 2 AND 120
     OR COALESCE(p_type,'') NOT IN ('asset','liability','equity','revenue','expense')
     OR p_opening_balance IS NULL
     OR p_opening_balance::TEXT IN ('NaN','Infinity','-Infinity')
     OR abs(p_opening_balance) > 1000000000000 THEN
    RAISE EXCEPTION 'Chart-of-accounts details are invalid' USING ERRCODE = '22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(p_business_id::TEXT || ':coa:' || upper(btrim(p_code)),0));
  IF EXISTS (
    SELECT 1 FROM public.accounts a
    WHERE a.business_id=p_business_id AND upper(a.code)=upper(btrim(p_code))
  ) THEN
    RAISE EXCEPTION 'This account code already exists in the business' USING ERRCODE = '23505';
  END IF;
  INSERT INTO public.accounts (
    business_id, code, name, type, opening_balance, is_active, is_cash
  ) VALUES (
    p_business_id, upper(btrim(p_code)), btrim(p_name), p_type,
    round(p_opening_balance,2), TRUE, FALSE
  ) RETURNING * INTO v_account;

  INSERT INTO public.finance_record_actions (
    business_id, actor_id, record_type, record_id, action, after_state
  ) VALUES (
    p_business_id, v_actor.id, 'chart_account', v_account.id, 'created', to_jsonb(v_account)
  );
  RETURN v_account.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_journal_entry_with_lines(
  p_business_id UUID,
  p_date DATE,
  p_reference TEXT,
  p_description TEXT,
  p_currency TEXT,
  p_lines JSONB
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_entry public.journal_entries%ROWTYPE;
  v_line JSONB;
  v_account_id UUID;
  v_line_debit NUMERIC;
  v_line_credit NUMERIC;
  v_debit NUMERIC := 0;
  v_credit NUMERIC := 0;
  v_currency TEXT := upper(COALESCE(NULLIF(btrim(p_currency),''),'NGN'));
  v_entry_number TEXT;
  v_period_status TEXT;
  v_lines_after JSONB;
  v_count INTEGER := 0;
BEGIN
  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND s.role IN ('owner','admin','manager')
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Only an active owner, admin or manager may post journal entries'
      USING ERRCODE = '42501';
  END IF;
  IF p_date IS NULL OR p_date > CURRENT_DATE
     OR length(COALESCE(p_reference,'')) > 120
     OR length(COALESCE(p_description,'')) > 2000
     OR v_currency !~ '^[A-Z]{3}
  SELECT fp.status INTO v_period_status
  FROM public.avenize_fiscal_periods fp
  WHERE fp.business_id = p_business_id
    AND p_date BETWEEN fp.period_start AND fp.period_end
  ORDER BY fp.period_start DESC
  LIMIT 1;
  IF v_period_status = 'closed' THEN
    RAISE EXCEPTION 'The selected fiscal period is closed' USING ERRCODE = '42501';
  END IF;

  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines) LOOP
    v_count := v_count + 1;
    IF jsonb_typeof(v_line) <> 'object' THEN
      RAISE EXCEPTION 'Journal lines must be objects' USING ERRCODE = '22023';
    END IF;
    v_account_id := NULLIF(v_line->>'account_id','')::UUID;
    v_line_debit := COALESCE(NULLIF(v_line->>'debit','')::NUMERIC,0);
    v_line_credit := COALESCE(NULLIF(v_line->>'credit','')::NUMERIC,0);
    IF v_account_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.accounts a
      WHERE a.id=v_account_id AND a.business_id=p_business_id AND COALESCE(a.is_active,TRUE)
    ) THEN
      RAISE EXCEPTION 'Every journal line must reference an active account in the selected business'
        USING ERRCODE = '22023';
    END IF;
    IF v_line_debit < 0 OR v_line_credit < 0
       OR v_line_debit > 1000000000000 OR v_line_credit > 1000000000000
       OR (v_line_debit = 0 AND v_line_credit = 0)
       OR (v_line_debit > 0 AND v_line_credit > 0) THEN
      RAISE EXCEPTION 'Each journal line must have one positive, bounded debit or credit'
        USING ERRCODE = '22023';
    END IF;
    IF NULLIF(v_line->>'currency','') IS NOT NULL AND upper(v_line->>'currency') <> v_currency THEN
      RAISE EXCEPTION 'Mixed-currency journal lines are not supported in one entry'
        USING ERRCODE = '22023';
    END IF;
    v_debit := v_debit + v_line_debit;
    v_credit := v_credit + v_line_credit;
  END LOOP;
  IF v_count < 2 OR v_debit <= 0 OR round(v_debit,2) <> round(v_credit,2) THEN
    RAISE EXCEPTION 'Journal entry is not balanced: debit % credit %',v_debit,v_credit
      USING ERRCODE = '22023';
  END IF;

  v_entry_number := 'JE-' || to_char(clock_timestamp(),'YYYYMMDDHH24MISSMS') || '-' || upper(substr(gen_random_uuid()::TEXT,1,8));
  INSERT INTO public.journal_entries (
    business_id, entry_number, date, reference, description, status,
    posted_by, posted_at, currency, created_at, updated_at
  ) VALUES (
    p_business_id, v_entry_number, p_date, NULLIF(btrim(p_reference),''),
    NULLIF(btrim(p_description),''), 'posted', auth.uid(), NOW(), v_currency, NOW(), NOW()
  ) RETURNING * INTO v_entry;

  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines) LOOP
    INSERT INTO public.journal_lines (
      business_id, journal_entry_id, account_id, debit, credit,
      description, currency, created_at
    ) VALUES (
      p_business_id, v_entry.id, (v_line->>'account_id')::UUID,
      COALESCE(NULLIF(v_line->>'debit','')::NUMERIC,0),
      COALESCE(NULLIF(v_line->>'credit','')::NUMERIC,0),
      NULLIF(btrim(v_line->>'description'),''), v_currency, NOW()
    );
  END LOOP;
  SELECT COALESCE(jsonb_agg(to_jsonb(jl) ORDER BY jl.created_at, jl.id),'[]'::JSONB)
  INTO v_lines_after FROM public.journal_lines jl WHERE jl.journal_entry_id=v_entry.id;

  INSERT INTO public.finance_record_actions (
    business_id, actor_id, record_type, record_id, action, after_state
  ) VALUES (
    p_business_id, v_actor.id, 'journal_entry', v_entry.id, 'created',
    jsonb_build_object('entry',to_jsonb(v_entry),'lines',v_lines_after)
  );
  RETURN v_entry.id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_chart_account(UUID,TEXT,TEXT,TEXT,NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_chart_account(UUID,TEXT,TEXT,TEXT,NUMERIC) TO authenticated;
REVOKE ALL ON FUNCTION public.create_journal_entry_with_lines(UUID,DATE,TEXT,TEXT,TEXT,JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_journal_entry_with_lines(UUID,DATE,TEXT,TEXT,TEXT,JSONB) TO authenticated;

-- This posting primitive is only for nested, trusted accounting workflows.
-- Browser clients use the guarded manual-entry RPC above instead.
REVOKE ALL ON FUNCTION public.avenize_post_journal_entry(UUID,DATE,TEXT,JSONB,TEXT,TEXT,UUID,TEXT,TEXT) FROM PUBLIC, anon, authenticated;

     OR p_lines IS NULL OR jsonb_typeof(p_lines) <> 'array' THEN
    RAISE EXCEPTION 'Journal entry header or line type is invalid' USING ERRCODE = '22023';
  END IF;
  -- Keep array-only functions outside the type predicate: PostgreSQL is free
  -- to reorder boolean expressions, so jsonb_array_length(object) is unsafe.
  IF jsonb_array_length(p_lines) < 2 OR jsonb_array_length(p_lines) > 100 THEN
    RAISE EXCEPTION 'Journal entry must contain between 2 and 100 lines' USING ERRCODE = '22023';
  END IF;
  SELECT fp.status INTO v_period_status
  FROM public.avenize_fiscal_periods fp
  WHERE fp.business_id = p_business_id
    AND p_date BETWEEN fp.period_start AND fp.period_end
  ORDER BY fp.period_start DESC
  LIMIT 1;
  IF v_period_status = 'closed' THEN
    RAISE EXCEPTION 'The selected fiscal period is closed' USING ERRCODE = '42501';
  END IF;

  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines) LOOP
    v_count := v_count + 1;
    IF jsonb_typeof(v_line) <> 'object' THEN
      RAISE EXCEPTION 'Journal lines must be objects' USING ERRCODE = '22023';
    END IF;
    v_account_id := NULLIF(v_line->>'account_id','')::UUID;
    v_line_debit := COALESCE(NULLIF(v_line->>'debit','')::NUMERIC,0);
    v_line_credit := COALESCE(NULLIF(v_line->>'credit','')::NUMERIC,0);
    IF v_account_id IS NULL OR NOT EXISTS (
      SELECT 1 FROM public.accounts a
      WHERE a.id=v_account_id AND a.business_id=p_business_id AND COALESCE(a.is_active,TRUE)
    ) THEN
      RAISE EXCEPTION 'Every journal line must reference an active account in the selected business'
        USING ERRCODE = '22023';
    END IF;
    IF v_line_debit < 0 OR v_line_credit < 0
       OR v_line_debit > 1000000000000 OR v_line_credit > 1000000000000
       OR (v_line_debit = 0 AND v_line_credit = 0)
       OR (v_line_debit > 0 AND v_line_credit > 0) THEN
      RAISE EXCEPTION 'Each journal line must have one positive, bounded debit or credit'
        USING ERRCODE = '22023';
    END IF;
    IF NULLIF(v_line->>'currency','') IS NOT NULL AND upper(v_line->>'currency') <> v_currency THEN
      RAISE EXCEPTION 'Mixed-currency journal lines are not supported in one entry'
        USING ERRCODE = '22023';
    END IF;
    v_debit := v_debit + v_line_debit;
    v_credit := v_credit + v_line_credit;
  END LOOP;
  IF v_count < 2 OR v_debit <= 0 OR round(v_debit,2) <> round(v_credit,2) THEN
    RAISE EXCEPTION 'Journal entry is not balanced: debit % credit %',v_debit,v_credit
      USING ERRCODE = '22023';
  END IF;

  v_entry_number := 'JE-' || to_char(clock_timestamp(),'YYYYMMDDHH24MISSMS') || '-' || upper(substr(gen_random_uuid()::TEXT,1,8));
  INSERT INTO public.journal_entries (
    business_id, entry_number, date, reference, description, status,
    posted_by, posted_at, currency, created_at, updated_at
  ) VALUES (
    p_business_id, v_entry_number, p_date, NULLIF(btrim(p_reference),''),
    NULLIF(btrim(p_description),''), 'posted', auth.uid(), NOW(), v_currency, NOW(), NOW()
  ) RETURNING * INTO v_entry;

  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines) LOOP
    INSERT INTO public.journal_lines (
      business_id, journal_entry_id, account_id, debit, credit,
      description, currency, created_at
    ) VALUES (
      p_business_id, v_entry.id, (v_line->>'account_id')::UUID,
      COALESCE(NULLIF(v_line->>'debit','')::NUMERIC,0),
      COALESCE(NULLIF(v_line->>'credit','')::NUMERIC,0),
      NULLIF(btrim(v_line->>'description'),''), v_currency, NOW()
    );
  END LOOP;
  SELECT COALESCE(jsonb_agg(to_jsonb(jl) ORDER BY jl.created_at, jl.id),'[]'::JSONB)
  INTO v_lines_after FROM public.journal_lines jl WHERE jl.journal_entry_id=v_entry.id;

  INSERT INTO public.finance_record_actions (
    business_id, actor_id, record_type, record_id, action, after_state
  ) VALUES (
    p_business_id, v_actor.id, 'journal_entry', v_entry.id, 'created',
    jsonb_build_object('entry',to_jsonb(v_entry),'lines',v_lines_after)
  );
  RETURN v_entry.id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_chart_account(UUID,TEXT,TEXT,TEXT,NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_chart_account(UUID,TEXT,TEXT,TEXT,NUMERIC) TO authenticated;
REVOKE ALL ON FUNCTION public.create_journal_entry_with_lines(UUID,DATE,TEXT,TEXT,TEXT,JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_journal_entry_with_lines(UUID,DATE,TEXT,TEXT,TEXT,JSONB) TO authenticated;

-- This posting primitive is only for nested, trusted accounting workflows.
-- Browser clients use the guarded manual-entry RPC above instead.
REVOKE ALL ON FUNCTION public.avenize_post_journal_entry(UUID,DATE,TEXT,JSONB,TEXT,TEXT,UUID,TEXT,TEXT) FROM PUBLIC, anon, authenticated;
