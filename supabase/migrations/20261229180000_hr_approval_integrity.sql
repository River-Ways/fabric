-- HR approval and leave-balance integrity closure.
-- All leave lifecycle transitions and expense approvals are server-authorized,
-- target-business scoped, and atomic. Browser-side role checks remain UX only.

BEGIN;

ALTER TABLE public.leave_requests
  ADD COLUMN IF NOT EXISTS business_id uuid REFERENCES public.businesses(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS leave_type_id uuid REFERENCES public.leave_types(id),
  ADD COLUMN IF NOT EXISTS approved_by uuid REFERENCES public.staff(id),
  ADD COLUMN IF NOT EXISTS approved_at timestamptz,
  ADD COLUMN IF NOT EXISTS rejection_reason text,
  ADD COLUMN IF NOT EXISTS total_days numeric(5,1),
  ADD COLUMN IF NOT EXISTS days_requested numeric(5,1),
  ADD COLUMN IF NOT EXISTS half_day boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS half_day_period text,
  ADD COLUMN IF NOT EXISTS rejected_by uuid REFERENCES public.staff(id),
  ADD COLUMN IF NOT EXISTS rejected_at timestamptz,
  ADD COLUMN IF NOT EXISTS created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

ALTER TABLE public.expense_claims
  ADD COLUMN IF NOT EXISTS approved_by uuid REFERENCES public.staff(id),
  ADD COLUMN IF NOT EXISTS approved_at timestamptz,
  ADD COLUMN IF NOT EXISTS approver_comments text,
  ADD COLUMN IF NOT EXISTS rejected_by uuid REFERENCES public.staff(id),
  ADD COLUMN IF NOT EXISTS rejected_at timestamptz,
  ADD COLUMN IF NOT EXISTS reimbursed_at timestamptz,
  ADD COLUMN IF NOT EXISTS reimbursed_by uuid REFERENCES public.staff(id),
  ADD COLUMN IF NOT EXISTS updated_at timestamptz NOT NULL DEFAULT now();

-- The old broad same-business FOR ALL policy OR-ed with the own-row policy.
-- Replace it with read-only policies; every write now goes through a guarded RPC.
DROP POLICY IF EXISTS "Leave requests same business" ON public.leave_requests;
DROP POLICY IF EXISTS "Staff access own leave_requests" ON public.leave_requests;
DROP POLICY IF EXISTS leave_requests_own_read ON public.leave_requests;
DROP POLICY IF EXISTS leave_requests_approver_read ON public.leave_requests;

CREATE POLICY leave_requests_own_read
  ON public.leave_requests FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = leave_requests.staff_id
      AND s.user_id = (select auth.uid())
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
  ));

CREATE POLICY leave_requests_approver_read
  ON public.leave_requests FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = (select auth.uid())
      AND s.business_id = leave_requests.business_id
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
      AND s.role IN ('owner', 'admin', 'manager')
  ));

UPDATE public.leave_requests lr
SET business_id = s.business_id
FROM public.staff s
WHERE s.id = lr.staff_id AND lr.business_id IS NULL;

UPDATE public.leave_requests lr
SET total_days = COALESCE(
  lr.total_days,
  lr.days_requested,
  CASE WHEN COALESCE(lr.half_day, false) THEN 0.5 ELSE (lr.end_date - lr.start_date + 1)::numeric(5,1) END
)
WHERE lr.total_days IS NULL;

UPDATE public.leave_requests
SET days_requested = total_days
WHERE days_requested IS NULL;

ALTER TABLE public.leave_requests
  ALTER COLUMN total_days SET NOT NULL,
  ALTER COLUMN days_requested SET NOT NULL;

REVOKE ALL ON TABLE public.leave_requests FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.leave_requests TO authenticated;

-- Leave balances are a ledger projection. The client may read its own balance,
-- but only the transaction-bound leave RPCs may mutate it.
REVOKE ALL ON TABLE public.leave_balances FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.leave_balances TO authenticated;

-- Expense claims are read-only to clients; submissions and status transitions
-- move to RPCs so callers cannot forge status or approval metadata.
DROP POLICY IF EXISTS "Staff can create own expenses" ON public.expense_claims;
DROP POLICY IF EXISTS expense_claims_own_insert ON public.expense_claims;
DROP POLICY IF EXISTS "Staff can update own pending expenses" ON public.expense_claims;
DROP POLICY IF EXISTS "Admins can manage all expenses" ON public.expense_claims;
DROP POLICY IF EXISTS expense_claims_admin_read ON public.expense_claims;

CREATE POLICY expense_claims_admin_read
  ON public.expense_claims FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = (select auth.uid())
      AND s.business_id = expense_claims.business_id
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
      AND s.role IN ('owner', 'admin', 'manager')
  ));

REVOKE ALL ON TABLE public.expense_claims FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.expense_claims TO authenticated;

CREATE OR REPLACE FUNCTION public.submit_leave_request(
  p_staff_id uuid,
  p_leave_type_id uuid,
  p_start_date date,
  p_end_date date,
  p_half_day boolean DEFAULT false,
  p_half_day_period text DEFAULT NULL,
  p_reason text DEFAULT NULL
) RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_leave_type public.leave_types%ROWTYPE;
  v_request public.leave_requests%ROWTYPE;
  v_days numeric(5,1);
  v_year integer;
BEGIN
  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.user_id = (select auth.uid())
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_staff.id IS NULL OR v_staff.business_id IS NULL THEN
    RAISE EXCEPTION 'Active business membership required.' USING ERRCODE='42501';
  END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date < p_start_date THEN
    RAISE EXCEPTION 'Leave dates are invalid.' USING ERRCODE='22023';
  END IF;
  IF COALESCE(p_half_day, false) AND p_start_date <> p_end_date THEN
    RAISE EXCEPTION 'A half-day request must cover one date.' USING ERRCODE='22023';
  END IF;
  IF COALESCE(p_half_day, false) AND p_half_day_period NOT IN ('morning', 'afternoon') THEN
    RAISE EXCEPTION 'Choose a valid half-day period.' USING ERRCODE='22023';
  END IF;
  IF length(COALESCE(p_reason, '')) > 2000 THEN
    RAISE EXCEPTION 'Leave reason is too long.' USING ERRCODE='22023';
  END IF;

  SELECT * INTO v_leave_type
  FROM public.leave_types lt
  WHERE lt.id = p_leave_type_id
    AND lt.business_id = v_staff.business_id
    AND COALESCE(lt.is_active, true);

  IF v_leave_type.id IS NULL THEN
    RAISE EXCEPTION 'Leave type is not available in this business.' USING ERRCODE='42501';
  END IF;

  v_days := CASE WHEN COALESCE(p_half_day, false) THEN 0.5 ELSE (p_end_date - p_start_date + 1)::numeric(5,1) END;
  v_year := EXTRACT(YEAR FROM p_start_date)::integer;

  INSERT INTO public.leave_requests (
    business_id, staff_id, leave_type_id, start_date, end_date,
    total_days, days_requested, half_day, half_day_period, reason, status
  ) VALUES (
    v_staff.business_id, v_staff.id, p_leave_type_id, p_start_date, p_end_date,
    v_days, v_days, COALESCE(p_half_day, false),
    CASE WHEN COALESCE(p_half_day, false) THEN p_half_day_period ELSE NULL END,
    NULLIF(btrim(p_reason), ''), 'pending'
  )
  RETURNING * INTO v_request;

  INSERT INTO public.leave_balances AS current_balance (
    staff_id, leave_type_id, year, total_days, used_days, pending_days
  ) VALUES (
    v_staff.id, p_leave_type_id, v_year, COALESCE(v_leave_type.days_per_year, 0), 0, v_days
  )
  ON CONFLICT (staff_id, leave_type_id, year)
  DO UPDATE SET pending_days =
    COALESCE(current_balance.pending_days, 0) + EXCLUDED.pending_days;

  RETURN v_request;
END;
$function$;

CREATE OR REPLACE FUNCTION public.approve_leave_request(
  p_request_id uuid,
  p_approved_by uuid,
  p_comments text DEFAULT NULL
) RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $function$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_target_staff_id uuid;
  v_target_staff_business_id uuid;
  v_actor_count integer;
  v_days_per_year numeric(5,1);
BEGIN
  SELECT lr.business_id, lr.staff_id, s.business_id
    INTO v_target_business_id, v_target_staff_id, v_target_staff_business_id
  FROM public.leave_requests lr
  LEFT JOIN public.staff s ON s.id = lr.staff_id
  WHERE lr.id = p_request_id;

  IF NOT FOUND OR v_target_staff_id IS NULL THEN
    RAISE EXCEPTION 'Leave request is not available.' USING ERRCODE='P0002';
  END IF;
  IF v_target_business_id IS NOT NULL
     AND v_target_staff_business_id IS NOT NULL
     AND v_target_business_id IS DISTINCT FROM v_target_staff_business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_target_business_id, v_target_staff_business_id);
  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager')
     OR p_approved_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests lr
  WHERE lr.id = p_request_id
    AND COALESCE(lr.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;

  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending.' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_request.staff_id AND s.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT COALESCE(lt.days_per_year, 0)
    INTO v_days_per_year
  FROM public.leave_types lt
  WHERE lt.id = v_request.leave_type_id
    AND lt.business_id = v_target_business_id;

  UPDATE public.leave_requests
  SET status = 'approved',
      approved_by = v_actor.id,
      approved_at = now(),
      updated_at = now()
  WHERE id = p_request_id
    AND COALESCE(business_id, v_target_business_id) = v_target_business_id;

  INSERT INTO public.leave_balances AS current_balance (
    staff_id, leave_type_id, year, total_days, used_days, pending_days
  ) VALUES (
    v_request.staff_id, v_request.leave_type_id,
    EXTRACT(YEAR FROM v_request.start_date)::integer,
    COALESCE(v_days_per_year, 0), v_request.total_days, 0
  )
  ON CONFLICT (staff_id, leave_type_id, year)
  DO UPDATE SET
    used_days = COALESCE(current_balance.used_days, 0) + EXCLUDED.used_days,
    pending_days = GREATEST(
      COALESCE(current_balance.pending_days, 0) - v_request.total_days, 0
    );

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.reject_leave_request(
  p_request_id uuid,
  p_rejected_by uuid,
  p_reason text
) RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $function$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_target_staff_id uuid;
  v_target_staff_business_id uuid;
  v_actor_count integer;
  v_days_per_year numeric(5,1);
BEGIN
  IF NULLIF(btrim(p_reason), '') IS NULL OR length(p_reason) > 2000 THEN
    RAISE EXCEPTION 'A rejection reason is required.' USING ERRCODE='22023';
  END IF;

  SELECT lr.business_id, lr.staff_id, s.business_id
    INTO v_target_business_id, v_target_staff_id, v_target_staff_business_id
  FROM public.leave_requests lr
  LEFT JOIN public.staff s ON s.id = lr.staff_id
  WHERE lr.id = p_request_id;

  IF NOT FOUND OR v_target_staff_id IS NULL THEN
    RAISE EXCEPTION 'Leave request is not available.' USING ERRCODE='P0002';
  END IF;
  IF v_target_business_id IS NOT NULL
     AND v_target_staff_business_id IS NOT NULL
     AND v_target_business_id IS DISTINCT FROM v_target_staff_business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_target_business_id, v_target_staff_business_id);
  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager')
     OR p_rejected_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests lr
  WHERE lr.id = p_request_id
    AND COALESCE(lr.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;

  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending.' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_request.staff_id AND s.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT COALESCE(lt.days_per_year, 0)
    INTO v_days_per_year
  FROM public.leave_types lt
  WHERE lt.id = v_request.leave_type_id
    AND lt.business_id = v_target_business_id;

  UPDATE public.leave_requests
  SET status = 'rejected',
      rejection_reason = p_reason,
      rejected_by = v_actor.id,
      rejected_at = now(),
      updated_at = now()
  WHERE id = p_request_id
    AND COALESCE(business_id, v_target_business_id) = v_target_business_id;

  INSERT INTO public.leave_balances AS current_balance (
    staff_id, leave_type_id, year, total_days, used_days, pending_days
  ) VALUES (
    v_request.staff_id, v_request.leave_type_id,
    EXTRACT(YEAR FROM v_request.start_date)::integer,
    COALESCE(v_days_per_year, 0), 0, 0
  )
  ON CONFLICT (staff_id, leave_type_id, year)
  DO UPDATE SET pending_days = GREATEST(
    COALESCE(current_balance.pending_days, 0) - v_request.total_days, 0
  );

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.submit_expense_claim(
  p_staff_id uuid,
  p_category_id uuid,
  p_amount numeric,
  p_currency text,
  p_description text,
  p_expense_date date,
  p_receipt_urls text[] DEFAULT ARRAY[]::text[]
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $function$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_claim public.expense_claims%ROWTYPE;
BEGIN
  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.user_id = (select auth.uid())
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_staff.id IS NULL OR v_staff.business_id IS NULL THEN
    RAISE EXCEPTION 'Active business membership required.' USING ERRCODE='42501';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount > 1000000000000 THEN
    RAISE EXCEPTION 'Expense amount must be positive and within the supported range.' USING ERRCODE='22023';
  END IF;
  IF p_currency IS NULL OR p_currency !~ '^[A-Z]{3}
  p_claim_id uuid,
  p_approved_by uuid,
  p_comments text DEFAULT NULL
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $function$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_target_staff_id uuid;
  v_target_staff_business_id uuid;
  v_actor_count integer;
BEGIN
  SELECT ec.business_id, ec.staff_id, s.business_id
    INTO v_target_business_id, v_target_staff_id, v_target_staff_business_id
  FROM public.expense_claims ec
  LEFT JOIN public.staff s ON s.id = ec.staff_id
  WHERE ec.id = p_claim_id;

  IF NOT FOUND OR v_target_staff_id IS NULL THEN
    RAISE EXCEPTION 'Expense claim is not available.' USING ERRCODE='P0002';
  END IF;
  IF v_target_business_id IS NOT NULL
     AND v_target_staff_business_id IS NOT NULL
     AND v_target_business_id IS DISTINCT FROM v_target_staff_business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_target_business_id, v_target_staff_business_id);
  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager')
     OR p_approved_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
    AND COALESCE(ec.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;

  IF v_claim.id IS NULL OR v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Expense claim is not pending.' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_claim.staff_id AND s.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.expense_claims
  SET status = 'approved',
      approved_by = v_actor.id,
      approved_at = now(),
      approver_comments = p_comments,
      updated_at = now()
  WHERE id = p_claim_id
    AND COALESCE(business_id, v_target_business_id) = v_target_business_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.reject_expense_claim(
  p_claim_id uuid,
  p_rejected_by uuid,
  p_reason text
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $function$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_target_staff_id uuid;
  v_target_staff_business_id uuid;
  v_actor_count integer;
BEGIN
  IF NULLIF(btrim(p_reason), '') IS NULL OR length(p_reason) > 2000 THEN
    RAISE EXCEPTION 'A rejection reason is required.' USING ERRCODE='22023';
  END IF;

  SELECT ec.business_id, ec.staff_id, s.business_id
    INTO v_target_business_id, v_target_staff_id, v_target_staff_business_id
  FROM public.expense_claims ec
  LEFT JOIN public.staff s ON s.id = ec.staff_id
  WHERE ec.id = p_claim_id;

  IF NOT FOUND OR v_target_staff_id IS NULL THEN
    RAISE EXCEPTION 'Expense claim is not available.' USING ERRCODE='P0002';
  END IF;
  IF v_target_business_id IS NOT NULL
     AND v_target_staff_business_id IS NOT NULL
     AND v_target_business_id IS DISTINCT FROM v_target_staff_business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_target_business_id, v_target_staff_business_id);
  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager')
     OR p_rejected_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
    AND COALESCE(ec.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;

  IF v_claim.id IS NULL OR v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Expense claim is not pending.' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_claim.staff_id AND s.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.expense_claims
  SET status = 'rejected',
      approver_comments = p_reason,
      rejected_by = v_actor.id,
      rejected_at = now(),
      updated_at = now()
  WHERE id = p_claim_id
    AND COALESCE(business_id, v_target_business_id) = v_target_business_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.mark_expense_claim_reimbursed(
  p_claim_id uuid,
  p_reimbursed_by uuid
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $function$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_target_staff_id uuid;
  v_target_staff_business_id uuid;
  v_actor_count integer;
BEGIN
  SELECT ec.business_id, ec.staff_id, s.business_id
    INTO v_target_business_id, v_target_staff_id, v_target_staff_business_id
  FROM public.expense_claims ec
  LEFT JOIN public.staff s ON s.id = ec.staff_id
  WHERE ec.id = p_claim_id;

  IF NOT FOUND OR v_target_staff_id IS NULL THEN
    RAISE EXCEPTION 'Expense claim is not available.' USING ERRCODE='P0002';
  END IF;
  IF v_target_business_id IS NOT NULL
     AND v_target_staff_business_id IS NOT NULL
     AND v_target_business_id IS DISTINCT FROM v_target_staff_business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_target_business_id, v_target_staff_business_id);
  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR v_actor.role NOT IN ('owner','admin')
     OR p_reimbursed_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
    AND COALESCE(ec.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;

  IF v_claim.id IS NULL OR v_claim.status <> 'approved' THEN
    RAISE EXCEPTION 'Only an approved claim can be reimbursed.' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_claim.staff_id AND s.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.expense_claims
  SET status = 'reimbursed',
      reimbursed_by = v_actor.id,
      reimbursed_at = now(),
      updated_at = now()
  WHERE id = p_claim_id
    AND COALESCE(business_id, v_target_business_id) = v_target_business_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.submit_leave_request(uuid,uuid,date,date,boolean,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_leave_request(uuid,uuid,date,date,boolean,text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.approve_leave_request(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_leave_request(uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.reject_leave_request(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reject_leave_request(uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.submit_expense_claim(uuid,uuid,numeric,text,text,date,text[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_expense_claim(uuid,uuid,numeric,text,text,date,text[]) TO authenticated;
REVOKE ALL ON FUNCTION public.approve_expense_claim(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_expense_claim(uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.reject_expense_claim(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reject_expense_claim(uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.mark_expense_claim_reimbursed(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_expense_claim_reimbursed(uuid,uuid) TO authenticated;

COMMIT;
 THEN
    RAISE EXCEPTION 'Currency must be a three-letter uppercase code.' USING ERRCODE='22023';
  END IF;
  IF NULLIF(btrim(p_description), '') IS NULL OR length(p_description) > 2000 THEN
    RAISE EXCEPTION 'Expense description is required and must be 2,000 characters or fewer.' USING ERRCODE='22023';
  END IF;
  IF p_expense_date IS NULL THEN
    RAISE EXCEPTION 'Expense date is required.' USING ERRCODE='22023';
  END IF;
  IF COALESCE(array_length(p_receipt_urls, 1), 0) > 10 THEN
    RAISE EXCEPTION 'A claim may contain at most ten receipt references.' USING ERRCODE='22023';
  END IF;
  IF p_category_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.expense_categories ec
    WHERE ec.id = p_category_id AND ec.business_id = v_staff.business_id
  ) THEN
    RAISE EXCEPTION 'Expense category is not available in this business.' USING ERRCODE='42501';
  END IF;

  INSERT INTO public.expense_claims (
    business_id, staff_id, category_id, amount, currency,
    description, expense_date, status, receipt_urls
  ) VALUES (
    v_staff.business_id, v_staff.id, p_category_id, p_amount, p_currency,
    btrim(p_description), p_expense_date, 'pending',
    COALESCE(p_receipt_urls, ARRAY[]::text[])
  )
  RETURNING * INTO v_claim;

  RETURN v_claim;
END;
$function$;

CREATE OR REPLACE FUNCTION public.approve_expense_claim(
  p_claim_id uuid,
  p_approved_by uuid,
  p_comments text DEFAULT NULL
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $function$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_target_staff_id uuid;
  v_target_staff_business_id uuid;
  v_actor_count integer;
BEGIN
  SELECT ec.business_id, ec.staff_id, s.business_id
    INTO v_target_business_id, v_target_staff_id, v_target_staff_business_id
  FROM public.expense_claims ec
  LEFT JOIN public.staff s ON s.id = ec.staff_id
  WHERE ec.id = p_claim_id;

  IF NOT FOUND OR v_target_staff_id IS NULL THEN
    RAISE EXCEPTION 'Expense claim is not available.' USING ERRCODE='P0002';
  END IF;
  IF v_target_business_id IS NOT NULL
     AND v_target_staff_business_id IS NOT NULL
     AND v_target_business_id IS DISTINCT FROM v_target_staff_business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_target_business_id, v_target_staff_business_id);
  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager')
     OR p_approved_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
    AND COALESCE(ec.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;

  IF v_claim.id IS NULL OR v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Expense claim is not pending.' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_claim.staff_id AND s.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.expense_claims
  SET status = 'approved',
      approved_by = v_actor.id,
      approved_at = now(),
      approver_comments = p_comments,
      updated_at = now()
  WHERE id = p_claim_id
    AND COALESCE(business_id, v_target_business_id) = v_target_business_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.reject_expense_claim(
  p_claim_id uuid,
  p_rejected_by uuid,
  p_reason text
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $function$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_target_staff_id uuid;
  v_target_staff_business_id uuid;
  v_actor_count integer;
BEGIN
  IF NULLIF(btrim(p_reason), '') IS NULL OR length(p_reason) > 2000 THEN
    RAISE EXCEPTION 'A rejection reason is required.' USING ERRCODE='22023';
  END IF;

  SELECT ec.business_id, ec.staff_id, s.business_id
    INTO v_target_business_id, v_target_staff_id, v_target_staff_business_id
  FROM public.expense_claims ec
  LEFT JOIN public.staff s ON s.id = ec.staff_id
  WHERE ec.id = p_claim_id;

  IF NOT FOUND OR v_target_staff_id IS NULL THEN
    RAISE EXCEPTION 'Expense claim is not available.' USING ERRCODE='P0002';
  END IF;
  IF v_target_business_id IS NOT NULL
     AND v_target_staff_business_id IS NOT NULL
     AND v_target_business_id IS DISTINCT FROM v_target_staff_business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_target_business_id, v_target_staff_business_id);
  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR v_actor.role NOT IN ('owner','admin','manager')
     OR p_rejected_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
    AND COALESCE(ec.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;

  IF v_claim.id IS NULL OR v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Expense claim is not pending.' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_claim.staff_id AND s.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.expense_claims
  SET status = 'rejected',
      approver_comments = p_reason,
      rejected_by = v_actor.id,
      rejected_at = now(),
      updated_at = now()
  WHERE id = p_claim_id
    AND COALESCE(business_id, v_target_business_id) = v_target_business_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$function$;

CREATE OR REPLACE FUNCTION public.mark_expense_claim_reimbursed(
  p_claim_id uuid,
  p_reimbursed_by uuid
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $function$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_target_staff_id uuid;
  v_target_staff_business_id uuid;
  v_actor_count integer;
BEGIN
  SELECT ec.business_id, ec.staff_id, s.business_id
    INTO v_target_business_id, v_target_staff_id, v_target_staff_business_id
  FROM public.expense_claims ec
  LEFT JOIN public.staff s ON s.id = ec.staff_id
  WHERE ec.id = p_claim_id;

  IF NOT FOUND OR v_target_staff_id IS NULL THEN
    RAISE EXCEPTION 'Expense claim is not available.' USING ERRCODE='P0002';
  END IF;
  IF v_target_business_id IS NOT NULL
     AND v_target_staff_business_id IS NOT NULL
     AND v_target_business_id IS DISTINCT FROM v_target_staff_business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;
  v_target_business_id := COALESCE(v_target_business_id, v_target_staff_business_id);
  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = (select auth.uid())
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.id IS NULL
     OR v_actor.role NOT IN ('owner','admin')
     OR p_reimbursed_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
    AND COALESCE(ec.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;

  IF v_claim.id IS NULL OR v_claim.status <> 'approved' THEN
    RAISE EXCEPTION 'Only an approved claim can be reimbursed.' USING ERRCODE='55000';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_claim.staff_id AND s.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.expense_claims
  SET status = 'reimbursed',
      reimbursed_by = v_actor.id,
      reimbursed_at = now(),
      updated_at = now()
  WHERE id = p_claim_id
    AND COALESCE(business_id, v_target_business_id) = v_target_business_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.submit_leave_request(uuid,uuid,date,date,boolean,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_leave_request(uuid,uuid,date,date,boolean,text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.approve_leave_request(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_leave_request(uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.reject_leave_request(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reject_leave_request(uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.approve_expense_claim(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_expense_claim(uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.reject_expense_claim(uuid,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reject_expense_claim(uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.mark_expense_claim_reimbursed(uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_expense_claim_reimbursed(uuid,uuid) TO authenticated;

COMMIT;
