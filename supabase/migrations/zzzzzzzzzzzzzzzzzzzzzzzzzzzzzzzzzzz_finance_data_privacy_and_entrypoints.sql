-- Finance records contain account numbers, balances, customer/supplier debt and
-- tax data. Restrict reads to the finance authority boundary and route all
-- client creation through validated, audited functions.

CREATE OR REPLACE FUNCTION public.can_access_finance(p_business_id UUID)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.business_id = p_business_id
      AND s.user_id = auth.uid()
      AND s.role IN ('owner', 'admin', 'manager')
      AND COALESCE(s.active, TRUE) = TRUE
      AND COALESCE(s.is_active, TRUE) = TRUE
  );
$$;
REVOKE ALL ON FUNCTION public.can_access_finance(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_access_finance(UUID) TO authenticated;

DROP POLICY IF EXISTS bank_accounts_member_manage ON public.bank_accounts;
DROP POLICY IF EXISTS bank_transactions_member_manage ON public.bank_transactions;
DROP POLICY IF EXISTS "Staff access bank_accounts" ON public.bank_accounts;
DROP POLICY IF EXISTS "Staff access bank_transactions" ON public.bank_transactions;
DROP POLICY IF EXISTS "Staff access debtors" ON public.debtors;
DROP POLICY IF EXISTS "Staff access creditors" ON public.creditors;
DROP POLICY IF EXISTS "Staff access vat_records" ON public.vat_records;
DROP POLICY IF EXISTS "Staff access wht_records" ON public.wht_records;
DROP POLICY IF EXISTS "Staff access tax_configurations" ON public.tax_configurations;

CREATE POLICY bank_accounts_select_finance_team
  ON public.bank_accounts FOR SELECT
  USING (public.can_access_finance(business_id));
CREATE POLICY bank_transactions_select_finance_team
  ON public.bank_transactions FOR SELECT
  USING (EXISTS (
    SELECT 1 FROM public.bank_accounts b
    WHERE b.id = bank_account_id
      AND public.can_access_finance(b.business_id)
  ));
CREATE POLICY debtors_select_finance_team
  ON public.debtors FOR SELECT
  USING (public.can_access_finance(business_id));
CREATE POLICY creditors_select_finance_team
  ON public.creditors FOR SELECT
  USING (public.can_access_finance(business_id));
CREATE POLICY vat_records_select_finance_team
  ON public.vat_records FOR SELECT
  USING (public.can_access_finance(business_id));
CREATE POLICY wht_records_select_finance_team
  ON public.wht_records FOR SELECT
  USING (public.can_access_finance(business_id));
CREATE POLICY tax_configurations_select_finance_team
  ON public.tax_configurations FOR SELECT
  USING (public.can_access_finance(business_id));

REVOKE INSERT, UPDATE, DELETE ON public.bank_accounts FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.bank_transactions FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.debtors FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.creditors FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.vat_records FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.wht_records FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.tax_configurations FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.bank_accounts TO authenticated;
GRANT SELECT ON public.bank_transactions TO authenticated;
GRANT SELECT ON public.debtors TO authenticated;
GRANT SELECT ON public.creditors TO authenticated;
GRANT SELECT ON public.vat_records TO authenticated;
GRANT SELECT ON public.wht_records TO authenticated;
GRANT SELECT ON public.tax_configurations TO authenticated;

-- The UI's bank-account creation contract requires a real chart-of-accounts
-- parent. Repair legacy bank rows before making that relationship mandatory.
ALTER TABLE public.bank_accounts
  ADD COLUMN IF NOT EXISTS account_id UUID;
DO $bank_account_gl_backfill$
DECLARE
  v_bank public.bank_accounts%ROWTYPE;
  v_gl_account_id UUID;
  v_code TEXT;
BEGIN
  FOR v_bank IN SELECT * FROM public.bank_accounts WHERE account_id IS NULL LOOP
    SELECT a.id INTO v_gl_account_id
    FROM public.accounts a
    WHERE a.business_id = v_bank.business_id
      AND a.bank_account_id IN (v_bank.id::TEXT, v_bank.account_number)
    ORDER BY CASE WHEN a.bank_account_id = v_bank.id::TEXT THEN 0 ELSE 1 END
    LIMIT 1;
    IF v_gl_account_id IS NULL THEN
      v_code := 'BANK-' || upper(substr(replace(v_bank.id::TEXT, '-', ''), 1, 12));
      INSERT INTO public.accounts (
        business_id, code, name, type, description, is_active, is_cash,
        bank_account_id, opening_balance, opening_balance_date
      ) VALUES (
        v_bank.business_id, v_code, COALESCE(NULLIF(v_bank.account_name,''), v_bank.bank_name),
        'asset', 'Bank ledger account for ' || v_bank.bank_name,
        COALESCE(v_bank.is_active, TRUE), TRUE, v_bank.id::TEXT,
        COALESCE(v_bank.balance, 0), COALESCE(v_bank.created_at::DATE, CURRENT_DATE)
      ) RETURNING id INTO v_gl_account_id;
    END IF;
    UPDATE public.bank_accounts SET account_id = v_gl_account_id WHERE id = v_bank.id;
  END LOOP;
END
$bank_account_gl_backfill$;
DO $bank_account_gl_fk$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.bank_accounts'::regclass
      AND conname='bank_accounts_account_id_fkey'
  ) THEN
    ALTER TABLE public.bank_accounts
      ADD CONSTRAINT bank_accounts_account_id_fkey
      FOREIGN KEY (account_id) REFERENCES public.accounts(id) ON DELETE RESTRICT;
  END IF;
END
$bank_account_gl_fk$;
ALTER TABLE public.bank_accounts ALTER COLUMN account_id SET NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS bank_accounts_account_id_uidx
  ON public.bank_accounts(account_id);

CREATE TABLE IF NOT EXISTS public.finance_record_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  actor_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  record_type TEXT NOT NULL CHECK (record_type IN ('bank_account','vat_record','wht_record','debtor','creditor')),
  record_id UUID NOT NULL,
  action TEXT NOT NULL CHECK (action = 'created'),
  after_state JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE public.finance_record_actions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.finance_record_actions FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.create_bank_account(
  p_business_id UUID,
  p_account_name TEXT,
  p_bank_name TEXT,
  p_account_number TEXT,
  p_account_type TEXT,
  p_balance NUMERIC
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_bank public.bank_accounts%ROWTYPE;
  v_bank_id UUID := gen_random_uuid();
  v_gl_account_id UUID;
  v_normalized_number TEXT;
  v_account_code TEXT;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501'; END IF;
  SELECT s.* INTO v_actor FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = p_business_id
    AND s.role IN ('owner','admin','manager')
    AND COALESCE(s.active, TRUE) = TRUE AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Finance access is required to add a bank account' USING ERRCODE = '42501'; END IF;

  v_normalized_number := regexp_replace(upper(btrim(COALESCE(p_account_number,''))), '[^A-Z0-9]', '', 'g');
  IF length(btrim(COALESCE(p_account_name,''))) NOT BETWEEN 2 AND 120
     OR length(btrim(COALESCE(p_bank_name,''))) NOT BETWEEN 2 AND 120
     OR length(v_normalized_number) NOT BETWEEN 4 AND 34
     OR COALESCE(p_account_type,'') NOT IN ('current','savings','fixed_deposit','other')
     OR p_balance IS NULL OR p_balance::TEXT IN ('NaN','Infinity','-Infinity')
     OR abs(p_balance) > 1000000000000 THEN
    RAISE EXCEPTION 'Bank account details are invalid' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_business_id::TEXT || ':bank:' || v_normalized_number, 0));
  IF EXISTS (
    SELECT 1 FROM public.bank_accounts b
    WHERE b.business_id = p_business_id
      AND regexp_replace(upper(b.account_number), '[^A-Z0-9]', '', 'g') = v_normalized_number
  ) THEN
    RAISE EXCEPTION 'This bank account number is already registered for the business'
      USING ERRCODE = '23505';
  END IF;

  v_account_code := 'BANK-' || upper(substr(replace(v_bank_id::TEXT, '-', ''), 1, 12));
  INSERT INTO public.accounts (
    business_id, code, name, type, description, is_active, is_cash,
    bank_account_id, opening_balance, opening_balance_date
  ) VALUES (
    p_business_id, v_account_code, btrim(p_account_name), 'asset',
    'Bank ledger account for ' || btrim(p_bank_name), TRUE, TRUE,
    v_bank_id::TEXT, p_balance, CURRENT_DATE
  ) RETURNING id INTO v_gl_account_id;

  INSERT INTO public.bank_accounts (
    id, business_id, account_id, bank_name, account_name, account_number, account_type,
    currency, balance, is_active
  ) VALUES (
    v_bank_id, p_business_id, v_gl_account_id, btrim(p_bank_name), btrim(p_account_name),
    btrim(p_account_number), p_account_type, 'NGN', p_balance, TRUE
  ) RETURNING * INTO v_bank;

  INSERT INTO public.finance_record_actions (
    business_id, actor_id, record_type, record_id, action, after_state
  ) VALUES (
    p_business_id, v_actor.id, 'bank_account', v_bank.id, 'created',
    jsonb_build_object('bank_account', to_jsonb(v_bank), 'ledger_account_id', v_gl_account_id)
  );
  RETURN v_bank.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_vat_record(
  p_business_id UUID,
  p_record_type TEXT,
  p_invoice_number TEXT,
  p_invoice_date DATE,
  p_client_name TEXT,
  p_base_amount NUMERIC,
  p_vat_amount NUMERIC
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_record public.vat_records%ROWTYPE;
BEGIN
  SELECT s.* INTO v_actor FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = p_business_id
    AND s.role IN ('owner','admin','manager')
    AND COALESCE(s.active, TRUE) = TRUE AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Finance access is required to create VAT records' USING ERRCODE = '42501'; END IF;
  IF p_record_type IS NULL OR p_record_type NOT IN ('sales','purchase')
     OR length(btrim(COALESCE(p_invoice_number,''))) NOT BETWEEN 1 AND 120
     OR length(btrim(COALESCE(p_client_name,''))) NOT BETWEEN 2 AND 160
     OR p_invoice_date IS NULL OR p_invoice_date > CURRENT_DATE
     OR p_base_amount IS NULL OR p_base_amount <= 0
     OR p_vat_amount IS NULL OR p_vat_amount < 0
     OR p_base_amount > 1000000000000 OR p_vat_amount > 1000000000000 THEN
    RAISE EXCEPTION 'VAT record details or amounts are invalid' USING ERRCODE = '22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(p_business_id::TEXT || ':vat:' || lower(btrim(p_invoice_number)), 0));
  IF EXISTS (SELECT 1 FROM public.vat_records v WHERE v.business_id=p_business_id AND lower(v.invoice_number)=lower(btrim(p_invoice_number))) THEN
    RAISE EXCEPTION 'This invoice number already has a VAT record' USING ERRCODE = '23505';
  END IF;
  INSERT INTO public.vat_records (
    business_id, record_type, invoice_number, invoice_date, client_name,
    base_amount, vat_amount, total_amount, status
  ) VALUES (
    p_business_id, p_record_type, btrim(p_invoice_number), p_invoice_date,
    btrim(p_client_name), round(p_base_amount,2), round(p_vat_amount,2),
    round(p_base_amount + p_vat_amount,2), 'pending'
  ) RETURNING * INTO v_record;
  INSERT INTO public.finance_record_actions (business_id,actor_id,record_type,record_id,action,after_state)
  VALUES (p_business_id,v_actor.id,'vat_record',v_record.id,'created',to_jsonb(v_record));
  RETURN v_record.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_wht_record(
  p_business_id UUID,
  p_record_type TEXT,
  p_beneficiary_name TEXT,
  p_service_type TEXT,
  p_gross_amount NUMERIC,
  p_withholding_rate NUMERIC
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_record public.wht_records%ROWTYPE;
BEGIN
  SELECT s.* INTO v_actor FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = p_business_id
    AND s.role IN ('owner','admin','manager')
    AND COALESCE(s.active, TRUE) = TRUE AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Finance access is required to create WHT records' USING ERRCODE = '42501'; END IF;
  IF p_record_type IS NULL OR p_record_type NOT IN ('withheld','received')
     OR length(btrim(COALESCE(p_beneficiary_name,''))) NOT BETWEEN 2 AND 160
     OR length(btrim(COALESCE(p_service_type,''))) NOT BETWEEN 2 AND 120
     OR p_gross_amount IS NULL OR p_gross_amount <= 0 OR p_gross_amount > 1000000000000
     OR p_withholding_rate IS NULL OR p_withholding_rate < 0 OR p_withholding_rate > 100 THEN
    RAISE EXCEPTION 'WHT record details or amounts are invalid' USING ERRCODE = '22023';
  END IF;
  INSERT INTO public.wht_records (
    business_id, record_type, beneficiary_name, service_type,
    gross_amount, withholding_rate, withholding_amount, status
  ) VALUES (
    p_business_id, p_record_type, btrim(p_beneficiary_name), btrim(p_service_type),
    round(p_gross_amount,2), round(p_withholding_rate,2),
    round(p_gross_amount * p_withholding_rate / 100,2), 'pending'
  ) RETURNING * INTO v_record;
  INSERT INTO public.finance_record_actions (business_id,actor_id,record_type,record_id,action,after_state)
  VALUES (p_business_id,v_actor.id,'wht_record',v_record.id,'created',to_jsonb(v_record));
  RETURN v_record.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_debtor_record(
  p_business_id UUID,
  p_client_name TEXT,
  p_client_email TEXT,
  p_client_phone TEXT,
  p_invoice_number TEXT,
  p_original_amount NUMERIC,
  p_outstanding_amount NUMERIC,
  p_due_date DATE
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_record public.debtors%ROWTYPE;
BEGIN
  SELECT s.* INTO v_actor FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = p_business_id
    AND s.role IN ('owner','admin','manager')
    AND COALESCE(s.active, TRUE) = TRUE AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Finance access is required to create debtor records' USING ERRCODE = '42501'; END IF;
  IF length(btrim(COALESCE(p_client_name,''))) NOT BETWEEN 2 AND 160
     OR length(btrim(COALESCE(p_invoice_number,''))) NOT BETWEEN 1 AND 120
     OR length(COALESCE(p_client_email,'')) > 254
     OR (NULLIF(btrim(p_client_email),'') IS NOT NULL AND p_client_email !~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$')
     OR length(COALESCE(p_client_phone,'')) > 40
     OR p_original_amount IS NULL OR p_original_amount <= 0 OR p_original_amount > 1000000000000
     OR p_outstanding_amount IS NULL OR p_outstanding_amount < 0 OR p_outstanding_amount > p_original_amount THEN
    RAISE EXCEPTION 'Debtor details or amounts are invalid' USING ERRCODE = '22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(p_business_id::TEXT || ':debtor:' || lower(btrim(p_invoice_number)), 0));
  IF EXISTS (SELECT 1 FROM public.debtors d WHERE d.business_id=p_business_id AND lower(d.invoice_number)=lower(btrim(p_invoice_number))) THEN
    RAISE EXCEPTION 'This invoice number already has a debtor record' USING ERRCODE = '23505';
  END IF;
  INSERT INTO public.debtors (
    business_id, client_name, client_email, client_phone, invoice_number,
    original_amount, outstanding_amount, due_date, status
  ) VALUES (
    p_business_id, btrim(p_client_name), NULLIF(btrim(p_client_email), ''),
    NULLIF(btrim(p_client_phone), ''), btrim(p_invoice_number),
    round(p_original_amount,2), round(p_outstanding_amount,2), p_due_date,
    CASE WHEN p_outstanding_amount = 0 THEN 'paid' ELSE 'outstanding' END
  ) RETURNING * INTO v_record;
  INSERT INTO public.finance_record_actions (business_id,actor_id,record_type,record_id,action,after_state)
  VALUES (p_business_id,v_actor.id,'debtor',v_record.id,'created',to_jsonb(v_record));
  RETURN v_record.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_creditor_record(
  p_business_id UUID,
  p_supplier_name TEXT,
  p_supplier_email TEXT,
  p_invoice_number TEXT,
  p_original_amount NUMERIC,
  p_outstanding_amount NUMERIC,
  p_due_date DATE
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_record public.creditors%ROWTYPE;
BEGIN
  SELECT s.* INTO v_actor FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = p_business_id
    AND s.role IN ('owner','admin','manager')
    AND COALESCE(s.active, TRUE) = TRUE AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Finance access is required to create creditor records' USING ERRCODE = '42501'; END IF;
  IF length(btrim(COALESCE(p_supplier_name,''))) NOT BETWEEN 2 AND 160
     OR length(btrim(COALESCE(p_invoice_number,''))) NOT BETWEEN 1 AND 120
     OR length(COALESCE(p_supplier_email,'')) > 254
     OR (NULLIF(btrim(p_supplier_email),'') IS NOT NULL AND p_supplier_email !~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$')
     OR p_original_amount IS NULL OR p_original_amount <= 0 OR p_original_amount > 1000000000000
     OR p_outstanding_amount IS NULL OR p_outstanding_amount < 0 OR p_outstanding_amount > p_original_amount THEN
    RAISE EXCEPTION 'Creditor details or amounts are invalid' USING ERRCODE = '22023';
  END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(p_business_id::TEXT || ':creditor:' || lower(btrim(p_invoice_number)), 0));
  IF EXISTS (SELECT 1 FROM public.creditors c WHERE c.business_id=p_business_id AND lower(c.invoice_number)=lower(btrim(p_invoice_number))) THEN
    RAISE EXCEPTION 'This invoice number already has a creditor record' USING ERRCODE = '23505';
  END IF;
  INSERT INTO public.creditors (
    business_id, supplier_name, supplier_email, invoice_number,
    original_amount, outstanding_amount, due_date, status
  ) VALUES (
    p_business_id, btrim(p_supplier_name), NULLIF(btrim(p_supplier_email), ''),
    btrim(p_invoice_number), round(p_original_amount,2), round(p_outstanding_amount,2),
    p_due_date, CASE WHEN p_outstanding_amount = 0 THEN 'paid' ELSE 'outstanding' END
  ) RETURNING * INTO v_record;
  INSERT INTO public.finance_record_actions (business_id,actor_id,record_type,record_id,action,after_state)
  VALUES (p_business_id,v_actor.id,'creditor',v_record.id,'created',to_jsonb(v_record));
  RETURN v_record.id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_bank_account(UUID,TEXT,TEXT,TEXT,TEXT,NUMERIC) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_vat_record(UUID,TEXT,TEXT,DATE,TEXT,NUMERIC,NUMERIC) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_wht_record(UUID,TEXT,TEXT,TEXT,NUMERIC,NUMERIC) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_debtor_record(UUID,TEXT,TEXT,TEXT,TEXT,NUMERIC,NUMERIC,DATE) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.create_creditor_record(UUID,TEXT,TEXT,TEXT,TEXT,NUMERIC,NUMERIC,DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_bank_account(UUID,TEXT,TEXT,TEXT,TEXT,NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_vat_record(UUID,TEXT,TEXT,DATE,TEXT,NUMERIC,NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_wht_record(UUID,TEXT,TEXT,TEXT,NUMERIC,NUMERIC) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_debtor_record(UUID,TEXT,TEXT,TEXT,TEXT,NUMERIC,NUMERIC,DATE) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_creditor_record(UUID,TEXT,TEXT,TEXT,TEXT,NUMERIC,NUMERIC,DATE) TO authenticated;
