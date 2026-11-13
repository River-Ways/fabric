-- P1 operational data-contract closure:
-- 1) Leave requests are created/approved/rejected with tenant identity and
--    balance changes in one transaction.
-- 2) Bank accounts always have a linked GL asset account; direct member inserts
--    cannot bypass the owner/admin capability check.

BEGIN;

ALTER TABLE public.leave_types
  ADD COLUMN IF NOT EXISTS code TEXT,
  ADD COLUMN IF NOT EXISTS color TEXT DEFAULT '#6366F1',
  ADD COLUMN IF NOT EXISTS icon TEXT DEFAULT 'calendar',
  ADD COLUMN IF NOT EXISTS requires_approval BOOLEAN NOT NULL DEFAULT true,
  ADD COLUMN IF NOT EXISTS requires_document BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS days_carry_forward INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS carry_forward_expiry_months INTEGER,
  ADD COLUMN IF NOT EXISTS sort_order INTEGER NOT NULL DEFAULT 0;

UPDATE public.leave_types
SET code = lower(trim(both '_' from regexp_replace(lower(name), '[^a-z0-9]+', '_', 'g')))
  || '_' || replace(id::text, '-', '')
WHERE code IS NULL OR btrim(code) = '';

WITH duplicate_codes AS (
  SELECT id, row_number() OVER (PARTITION BY business_id, code ORDER BY id) AS rn
  FROM public.leave_types
  WHERE code IS NOT NULL
)
UPDATE public.leave_types lt
SET code = lt.code || '_' || replace(lt.id::text, '-', '')
FROM duplicate_codes d
WHERE d.id = lt.id AND d.rn > 1;

ALTER TABLE public.leave_types ALTER COLUMN code SET NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS leave_types_business_code_uidx
  ON public.leave_types (business_id, code);

ALTER TABLE public.leave_balances
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE public.leave_requests
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

DO $tenant_integrity$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.leave_requests lr
    JOIN public.staff s ON s.id = lr.staff_id
    WHERE lr.business_id IS NOT NULL
      AND lr.business_id <> s.business_id
  ) THEN
    RAISE EXCEPTION 'leave_requests contains staff/business mismatches; reconcile before applying tenant constraint';
  END IF;
END;
$tenant_integrity$;

UPDATE public.leave_requests lr
SET business_id = s.business_id
FROM public.staff s
WHERE lr.staff_id = s.id AND lr.business_id IS NULL;
UPDATE public.leave_requests
SET total_days = days_requested
WHERE total_days IS NULL;
ALTER TABLE public.leave_requests ALTER COLUMN business_id SET NOT NULL;
ALTER TABLE public.leave_requests ALTER COLUMN total_days SET NOT NULL;

DROP POLICY IF EXISTS "Staff can view active leave types" ON public.leave_types;
CREATE POLICY "Staff can view active leave types"
  ON public.leave_types FOR SELECT TO authenticated
  USING (
    COALESCE(is_active, true)
    AND business_id IN (SELECT business_id FROM public.get_current_staff())
  );

ALTER TABLE public.leave_requests
  ADD COLUMN IF NOT EXISTS total_days NUMERIC(5,1),
  ADD COLUMN IF NOT EXISTS days_requested NUMERIC(5,1),
  ADD COLUMN IF NOT EXISTS half_day BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS half_day_period TEXT,
  ADD COLUMN IF NOT EXISTS business_id UUID;

ALTER TABLE public.leave_requests
  DROP CONSTRAINT IF EXISTS leave_requests_half_day_period_check;
ALTER TABLE public.leave_requests
  ADD CONSTRAINT leave_requests_half_day_period_check
  CHECK (half_day_period IS NULL OR half_day_period IN ('morning', 'afternoon'))
  NOT VALID;
ALTER TABLE public.leave_requests
  VALIDATE CONSTRAINT leave_requests_half_day_period_check;

CREATE OR REPLACE FUNCTION public.create_leave_type(
  p_business_id UUID,
  p_name TEXT,
  p_days_per_year INTEGER DEFAULT NULL,
  p_is_paid BOOLEAN DEFAULT true
)
RETURNS public.leave_types
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $
DECLARE
  v_actor public.staff%ROWTYPE;
  v_actor_count INTEGER;
  v_base_code TEXT;
  v_code TEXT;
  v_suffix INTEGER := 1;
  v_type public.leave_types%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL
     OR NULLIF(btrim(p_name), '') IS NULL OR length(p_name) > 120
     OR (p_days_per_year IS NOT NULL AND p_days_per_year NOT BETWEEN 1 AND 366) THEN
    RAISE EXCEPTION 'Invalid leave type details' USING ERRCODE = '22023';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true)
  FOR UPDATE;
  IF COALESCE(v_actor.role, '') NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_business_id::text || ':leave-type-codes', 0));
  v_base_code := trim(both '_' from regexp_replace(lower(btrim(p_name)), '[^a-z0-9]+', '_', 'g'));
  IF v_base_code = '' THEN
    RAISE EXCEPTION 'Leave type name must contain letters or numbers' USING ERRCODE = '22023';
  END IF;
  v_code := v_base_code;
  WHILE EXISTS (
    SELECT 1 FROM public.leave_types lt
    WHERE lt.business_id = p_business_id AND lt.code = v_code
  ) LOOP
    v_suffix := v_suffix + 1;
    v_code := v_base_code || '_' || v_suffix::TEXT;
  END LOOP;

  INSERT INTO public.leave_types (
    business_id, name, code, days_per_year, is_paid, is_active,
    requires_approval, requires_document, sort_order
  ) VALUES (
    p_business_id, btrim(p_name), v_code, p_days_per_year, COALESCE(p_is_paid, true), true,
    true, false,
    COALESCE((SELECT MAX(sort_order) + 1 FROM public.leave_types WHERE business_id = p_business_id), 0)
  )
  RETURNING * INTO v_type;
  RETURN v_type;
END;
$;

CREATE OR REPLACE FUNCTION public.create_leave_request(
  p_business_id UUID,
  p_leave_type_id UUID,
  p_start_date DATE,
  p_end_date DATE,
  p_total_days NUMERIC,
  p_half_day BOOLEAN DEFAULT false,
  p_half_day_period TEXT DEFAULT NULL,
  p_reason TEXT DEFAULT NULL
)
RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_type public.leave_types%ROWTYPE;
  v_balance public.leave_balances%ROWTYPE;
  v_request public.leave_requests%ROWTYPE;
  v_actor_count INTEGER;
  v_request_status TEXT;
  v_year INTEGER;
  v_entitlement NUMERIC(5,1);
  v_used NUMERIC(5,1);
  v_pending NUMERIC(5,1);
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL OR p_leave_type_id IS NULL
     OR p_start_date IS NULL OR p_end_date IS NULL
     OR p_total_days IS NULL OR p_total_days <= 0
     OR p_end_date < p_start_date
     OR p_end_date - p_start_date > 365
     OR EXTRACT(YEAR FROM p_start_date) <> EXTRACT(YEAR FROM p_end_date)
     OR (COALESCE(p_half_day, false) AND (
       p_start_date <> p_end_date OR p_total_days <> 0.5
       OR COALESCE(p_half_day_period, '') NOT IN ('morning', 'afternoon')
     ))
     OR (NOT COALESCE(p_half_day, false) AND p_total_days <> (p_end_date - p_start_date + 1))
     OR length(COALESCE(p_reason, '')) > 2000 THEN
    RAISE EXCEPTION 'Invalid leave request details' USING ERRCODE = '22023';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true)
  FOR UPDATE;

  SELECT * INTO v_type
  FROM public.leave_types lt
  WHERE lt.id = p_leave_type_id
    AND lt.business_id = p_business_id
    AND COALESCE(lt.is_active, true)
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Leave type is not available for this business' USING ERRCODE = '23503';
  END IF;
  v_request_status := CASE WHEN COALESCE(v_type.requires_approval, true) THEN 'pending' ELSE 'approved' END;

  IF EXISTS (
    SELECT 1 FROM public.leave_requests lr
    WHERE lr.staff_id = v_actor.id
      AND COALESCE(lr.business_id, p_business_id) = p_business_id
      AND lr.status IN ('pending', 'approved')
      AND lr.start_date <= p_end_date
      AND lr.end_date >= p_start_date
  ) THEN
    RAISE EXCEPTION 'Leave request overlaps an existing pending or approved request' USING ERRCODE = '23505';
  END IF;

  v_year := EXTRACT(YEAR FROM p_start_date)::INTEGER;
  SELECT * INTO v_balance
  FROM public.leave_balances lb
  WHERE lb.staff_id = v_actor.id
    AND lb.leave_type_id = p_leave_type_id
    AND lb.year = v_year
  FOR UPDATE;

  v_entitlement := COALESCE(NULLIF(v_balance.total_days, 0), v_type.days_per_year);
  v_used := COALESCE(v_balance.used_days, 0);
  v_pending := COALESCE(v_balance.pending_days, 0);
  IF v_entitlement IS NOT NULL AND v_used + v_pending + p_total_days > v_entitlement THEN
    RAISE EXCEPTION 'Requested leave exceeds the available entitlement' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.leave_requests (
    business_id, staff_id, leave_type_id, start_date, end_date,
    total_days, days_requested, half_day, half_day_period, reason, status,
    approved_by, approved_at
  ) VALUES (
    p_business_id, v_actor.id, p_leave_type_id, p_start_date, p_end_date,
    p_total_days, p_total_days, COALESCE(p_half_day, false),
    CASE WHEN COALESCE(p_half_day, false) THEN p_half_day_period ELSE NULL END,
    NULLIF(btrim(p_reason), ''), v_request_status,
    CASE WHEN v_request_status = 'approved' THEN v_actor.id ELSE NULL END,
    CASE WHEN v_request_status = 'approved' THEN NOW() ELSE NULL END
  )
  RETURNING * INTO v_request;

  INSERT INTO public.leave_balances (
    staff_id, leave_type_id, year, total_days, used_days, pending_days
  ) VALUES (
    v_actor.id, p_leave_type_id, v_year, COALESCE(v_entitlement, 0),
    CASE WHEN v_request_status = 'approved' THEN p_total_days ELSE 0 END,
    CASE WHEN v_request_status = 'pending' THEN p_total_days ELSE 0 END
  )
  ON CONFLICT (staff_id, leave_type_id, year)
  DO UPDATE SET
    total_days = CASE
      WHEN public.leave_balances.total_days = 0 THEN EXCLUDED.total_days
      ELSE public.leave_balances.total_days
    END,
    pending_days = COALESCE(public.leave_balances.pending_days, 0) + EXCLUDED.pending_days,
    updated_at = NOW();

  RETURN v_request;
END;
$$;

CREATE OR REPLACE FUNCTION public.approve_leave_request(
  p_request_id UUID,
  p_approved_by UUID,
  p_comments TEXT DEFAULT NULL
)
RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_type public.leave_types%ROWTYPE;
  v_balance public.leave_balances%ROWTYPE;
  v_entitlement NUMERIC(5,1);
  v_business_id UUID;
  v_actor_count INTEGER;
  v_days NUMERIC(5,1);
  v_year INTEGER;
BEGIN
  SELECT lr.* INTO v_request
  FROM public.leave_requests lr
  WHERE lr.id = p_request_id
  FOR UPDATE;
  IF NOT FOUND OR v_request.staff_id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending or available' USING ERRCODE = 'P0002';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = v_request.staff_id;
  v_business_id := COALESCE(v_request.business_id, v_business_id);
  IF v_business_id IS NULL OR p_approved_by IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager')
     OR p_approved_by IS DISTINCT FROM v_actor.id
     OR v_request.staff_id = v_actor.id
     OR length(COALESCE(p_comments, '')) > 2000 THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_type
  FROM public.leave_types lt
  WHERE lt.id = v_request.leave_type_id
    AND lt.business_id = v_business_id
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Leave type is not in the request business' USING ERRCODE = '23503';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_request.staff_id
      AND s.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  v_days := COALESCE(v_request.total_days, v_request.days_requested);
  IF v_days IS NULL OR v_days <= 0 THEN
    RAISE EXCEPTION 'Leave request has invalid day count' USING ERRCODE = '22023';
  END IF;
  v_year := EXTRACT(YEAR FROM v_request.start_date)::INTEGER;
  SELECT * INTO v_balance
  FROM public.leave_balances lb
  WHERE lb.staff_id = v_request.staff_id
    AND lb.leave_type_id = v_request.leave_type_id
    AND lb.year = v_year
  FOR UPDATE;
  v_entitlement := COALESCE(NULLIF(v_balance.total_days, 0), v_type.days_per_year);
  IF v_entitlement IS NOT NULL
     AND COALESCE(v_balance.used_days, 0) + v_days > v_entitlement THEN
    RAISE EXCEPTION 'Approved leave would exceed the available entitlement' USING ERRCODE = '23514';
  END IF;

  UPDATE public.leave_requests
  SET business_id = v_business_id,
      status = 'approved',
      approved_by = v_actor.id,
      approved_at = NOW(),
      rejection_reason = NULLIF(btrim(p_comments), ''),
      updated_at = NOW()
  WHERE id = p_request_id;

  INSERT INTO public.leave_balances (
    staff_id, leave_type_id, year, total_days, used_days, pending_days
  ) VALUES (
    v_request.staff_id, v_request.leave_type_id, v_year,
    COALESCE(v_type.days_per_year, 0), v_days, 0
  )
  ON CONFLICT (staff_id, leave_type_id, year)
  DO UPDATE SET
    total_days = CASE
      WHEN public.leave_balances.total_days = 0 THEN EXCLUDED.total_days
      ELSE public.leave_balances.total_days
    END,
    used_days = COALESCE(public.leave_balances.used_days, 0) + v_days,
    pending_days = GREATEST(COALESCE(public.leave_balances.pending_days, 0) - v_days, 0),
    updated_at = NOW();

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_leave_request(
  p_request_id UUID,
  p_rejected_by UUID,
  p_reason TEXT
)
RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_business_id UUID;
  v_actor_count INTEGER;
  v_days NUMERIC(5,1);
  v_year INTEGER;
BEGIN
  SELECT lr.* INTO v_request
  FROM public.leave_requests lr
  WHERE lr.id = p_request_id
  FOR UPDATE;
  IF NOT FOUND OR v_request.staff_id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending or available' USING ERRCODE = 'P0002';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = v_request.staff_id;
  v_business_id := COALESCE(v_request.business_id, v_business_id);
  IF v_business_id IS NULL OR p_rejected_by IS NULL
     OR length(COALESCE(p_reason, '')) > 2000 THEN
    RAISE EXCEPTION 'Invalid rejection request' USING ERRCODE = '22023';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager')
     OR p_rejected_by IS DISTINCT FROM v_actor.id
     OR v_request.staff_id = v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_request.staff_id
      AND s.business_id = v_business_id
  ) OR NOT EXISTS (
    SELECT 1 FROM public.leave_types lt
    WHERE lt.id = v_request.leave_type_id
      AND lt.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_request.staff_id
      AND s.business_id = v_business_id
  ) OR NOT EXISTS (
    SELECT 1 FROM public.leave_types lt
    WHERE lt.id = v_request.leave_type_id
      AND lt.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  v_days := COALESCE(v_request.total_days, v_request.days_requested);
  v_year := EXTRACT(YEAR FROM v_request.start_date)::INTEGER;

  UPDATE public.leave_requests
  SET business_id = v_business_id,
      status = 'rejected',
      approved_by = v_actor.id,
      approved_at = NOW(),
      rejection_reason = NULLIF(btrim(p_reason), ''),
      updated_at = NOW()
  WHERE id = p_request_id;

  UPDATE public.leave_balances
  SET pending_days = GREATEST(COALESCE(pending_days, 0) - COALESCE(v_days, 0), 0),
      updated_at = NOW()
  WHERE staff_id = v_request.staff_id
    AND leave_type_id = v_request.leave_type_id
    AND year = v_year;

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$$;

-- Bank-account creation and GL linkage are one transaction. Store only the
-- last four account digits; the full number is not needed for account identity.
CREATE OR REPLACE FUNCTION public.create_bank_account(
  p_business_id UUID,
  p_bank_name TEXT,
  p_account_name TEXT,
  p_account_number TEXT,
  p_account_type TEXT DEFAULT 'current',
  p_opening_balance NUMERIC DEFAULT 0,
  p_currency TEXT DEFAULT 'NGN'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_actor_count INTEGER;
  v_code_number INTEGER;
  v_account_id UUID;
  v_bank_account_id UUID;
  v_digits TEXT;
  v_currency TEXT := upper(COALESCE(NULLIF(btrim(p_currency), ''), 'NGN'));
  v_account_type TEXT := lower(COALESCE(NULLIF(btrim(p_account_type), ''), 'current'));
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL
     OR NULLIF(btrim(p_bank_name), '') IS NULL
     OR NULLIF(btrim(p_account_name), '') IS NULL
     OR p_opening_balance IS NULL
     OR abs(p_opening_balance) > 1000000000000
     OR v_currency !~ '^[A-Z]{3}$'
     OR v_account_type NOT IN ('current', 'checking', 'savings', 'credit_card', 'other') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_BANK_ACCOUNT_DETAILS');
  END IF;

  v_digits := regexp_replace(COALESCE(p_account_number, ''), '[^0-9]', '', 'g');
  IF length(v_digits) < 4 OR length(v_digits) > 20 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_ACCOUNT_NUMBER');
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
  IF v_actor_count <> 1 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true)
  FOR UPDATE;
  IF COALESCE(v_actor.role, '') NOT IN ('owner', 'admin') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_business_id::text || ':bank-account-code', 0));
  SELECT COALESCE(MAX(
    CASE WHEN a.code ~ '^11[0-9]{2}$' THEN a.code::INTEGER END
  ), 1099) + 1
  INTO v_code_number
  FROM public.accounts a
  WHERE a.business_id = p_business_id;
  IF v_code_number > 1199 THEN
    RAISE EXCEPTION 'Bank asset account code range 1100-1199 is exhausted';
  END IF;

  INSERT INTO public.accounts (
    business_id, code, name, type, description, is_active, is_cash,
    bank_account_id, opening_balance, opening_balance_date
  ) VALUES (
    p_business_id, v_code_number::TEXT, 'Bank - ' || btrim(p_account_name),
    'asset', 'Linked bank account: ' || btrim(p_bank_name),
    true, true, right(v_digits, 4), p_opening_balance, CURRENT_DATE
  ) RETURNING id INTO v_account_id;

  INSERT INTO public.bank_accounts (
    business_id, account_id, name, bank_name, account_number,
    account_type, is_active, account_name, balance, currency
  ) VALUES (
    p_business_id, v_account_id, btrim(p_account_name), btrim(p_bank_name),
    right(v_digits, 4), v_account_type, true, btrim(p_account_name),
    p_opening_balance, v_currency
  ) RETURNING id INTO v_bank_account_id;

  RETURN jsonb_build_object(
    'ok', true,
    'bank_account_id', v_bank_account_id,
    'account_id', v_account_id,
    'account_code', v_code_number::TEXT,
    'account_number_last4', right(v_digits, 4),
    'currency', v_currency
  );
END;
$$;

DROP POLICY IF EXISTS "Bank accounts create" ON public.bank_accounts;
CREATE POLICY "Bank accounts create"
  ON public.bank_accounts FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = bank_accounts.business_id
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true)
      AND s.role IN ('owner', 'admin')
  ));

DROP POLICY IF EXISTS "Bank accounts update" ON public.bank_accounts;
CREATE POLICY "Bank accounts update"
  ON public.bank_accounts FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = bank_accounts.business_id
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true)
      AND s.role IN ('owner', 'admin')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = bank_accounts.business_id
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true)
      AND s.role IN ('owner', 'admin')
  ));

DROP POLICY IF EXISTS "Bank accounts delete" ON public.bank_accounts;
CREATE POLICY "Bank accounts delete"
  ON public.bank_accounts FOR DELETE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = bank_accounts.business_id
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true)
      AND s.role IN ('owner', 'admin')
  ));

REVOKE ALL ON FUNCTION public.create_leave_type(UUID, TEXT, INTEGER, BOOLEAN)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_leave_type(UUID, TEXT, INTEGER, BOOLEAN)
  TO authenticated;

REVOKE ALL ON FUNCTION public.create_leave_request(UUID, UUID, DATE, DATE, NUMERIC, BOOLEAN, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_leave_request(UUID, UUID, DATE, DATE, NUMERIC, BOOLEAN, TEXT, TEXT)
  TO authenticated;

REVOKE ALL ON FUNCTION public.approve_leave_request(UUID, UUID, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_leave_request(UUID, UUID, TEXT)
  TO authenticated;

REVOKE ALL ON FUNCTION public.reject_leave_request(UUID, UUID, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reject_leave_request(UUID, UUID, TEXT)
  TO authenticated;

REVOKE ALL ON FUNCTION public.create_bank_account(UUID, TEXT, TEXT, TEXT, TEXT, NUMERIC, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_bank_account(UUID, TEXT, TEXT, TEXT, TEXT, NUMERIC, TEXT)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.sync_legacy_attendance_writer()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $
DECLARE
  v_business_id UUID;
  v_timezone TEXT := 'Africa/Lagos';
  v_now TIMESTAMPTZ;
BEGIN
  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = NEW.staff_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true)
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'ACTIVE_STAFF_MEMBERSHIP_REQUIRED';
  END IF;
  IF NEW.business_id IS NOT NULL AND NEW.business_id <> v_business_id THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'ATTENDANCE_BUSINESS_MISMATCH';
  END IF;
  NEW.business_id := v_business_id;

  SELECT COALESCE(
    (
      SELECT NULLIF(BTRIM(ap.timezone), '')
      FROM public.attendance_policies ap
      WHERE ap.business_id = v_business_id
      LIMIT 1
    ),
    'Africa/Lagos'
  ) INTO v_timezone;

  IF TG_OP = 'INSERT' AND NEW.check_in_at IS NULL AND NEW.check_in IS NOT NULL THEN
    v_now := clock_timestamp();
    NEW.check_in_at := v_now;
    NEW.date := (v_now AT TIME ZONE v_timezone)::date;
    NEW.check_in := (v_now AT TIME ZONE v_timezone)::time;
    NEW.server_received_at := COALESCE(NEW.server_received_at, v_now);
  ELSIF TG_OP = 'UPDATE' AND NEW.check_in_at IS NULL
    AND NEW.check_in IS DISTINCT FROM OLD.check_in AND NEW.check_in IS NOT NULL THEN
    v_now := clock_timestamp();
    NEW.check_in_at := v_now;
    NEW.date := (v_now AT TIME ZONE v_timezone)::date;
    NEW.check_in := (v_now AT TIME ZONE v_timezone)::time;
    NEW.server_received_at := COALESCE(NEW.server_received_at, v_now);
  END IF;

  IF TG_OP = 'UPDATE' AND NEW.check_out_at IS NULL
    AND NEW.check_out IS DISTINCT FROM OLD.check_out AND NEW.check_out IS NOT NULL THEN
    v_now := clock_timestamp();
    NEW.check_out_at := v_now;
    NEW.check_out := (v_now AT TIME ZONE v_timezone)::time;
    IF NEW.check_in_at IS NOT NULL THEN
      NEW.work_hours := GREATEST(0, ROUND((EXTRACT(EPOCH FROM (v_now - NEW.check_in_at)) / 3600.0)::numeric, 2));
    END IF;
    NEW.server_received_at := COALESCE(NEW.server_received_at, v_now);
  END IF;

  RETURN NEW;
END;
$;

REVOKE ALL ON FUNCTION public.sync_legacy_attendance_writer() FROM PUBLIC, anon, authenticated;

COMMIT;
