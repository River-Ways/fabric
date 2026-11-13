-- Complete the expense approval/rejection/reimbursement lifecycle.
-- The UI previously bypassed the existing approve_expense_claim RPC for two
-- transitions, discarded rejection reasons, and updated rows by id alone.
-- These RPCs enforce actor role, tenant ownership, and legal state transitions.

ALTER TABLE public.expense_claims
  ADD COLUMN IF NOT EXISTS rejected_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS rejected_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT;

CREATE OR REPLACE FUNCTION public.approve_expense_claim(
  p_claim_id UUID,
  p_approved_by UUID,
  p_comments TEXT DEFAULT NULL
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, pg_temp
AS $$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_claim public.expense_claims%ROWTYPE;
BEGIN
  SELECT * INTO v_staff
    FROM public.staff
   WHERE user_id = auth.uid()
     AND COALESCE(is_active, active, true)
   LIMIT 1;

  IF v_staff.id IS NULL
     OR v_staff.role NOT IN ('owner', 'admin')
     OR p_approved_by IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_claim
    FROM public.expense_claims
   WHERE id = p_claim_id
   FOR UPDATE;

  IF v_claim.id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.staff s
        WHERE s.id = v_claim.staff_id
          AND s.business_id = v_staff.business_id
     ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending expense claims can be approved' USING ERRCODE = '55000';
  END IF;

  UPDATE public.expense_claims
     SET status = 'approved',
         approved_by = v_staff.id,
         approved_at = NOW(),
         approver_comments = NULLIF(BTRIM(p_comments), ''),
         updated_at = NOW()
   WHERE id = p_claim_id
   RETURNING * INTO v_claim;

  RETURN v_claim;
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_expense_claim(
  p_claim_id UUID,
  p_rejected_by UUID,
  p_comments TEXT
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, pg_temp
AS $$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_claim public.expense_claims%ROWTYPE;
BEGIN
  SELECT * INTO v_staff
    FROM public.staff
   WHERE user_id = auth.uid()
     AND COALESCE(is_active, active, true)
   LIMIT 1;

  IF v_staff.id IS NULL
     OR v_staff.role NOT IN ('owner', 'admin')
     OR p_rejected_by IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF NULLIF(BTRIM(p_comments), '') IS NULL THEN
    RAISE EXCEPTION 'A rejection reason is required' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_claim
    FROM public.expense_claims
   WHERE id = p_claim_id
   FOR UPDATE;

  IF v_claim.id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.staff s
        WHERE s.id = v_claim.staff_id
          AND s.business_id = v_staff.business_id
     ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending expense claims can be rejected' USING ERRCODE = '55000';
  END IF;

  UPDATE public.expense_claims
     SET status = 'rejected',
         rejected_by = v_staff.id,
         rejected_at = NOW(),
         rejection_reason = BTRIM(p_comments),
         updated_at = NOW()
   WHERE id = p_claim_id
   RETURNING * INTO v_claim;

  RETURN v_claim;
END;
$$;

CREATE OR REPLACE FUNCTION public.reimburse_expense_claim(
  p_claim_id UUID,
  p_reimbursed_by UUID,
  p_payment_reference TEXT DEFAULT NULL
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, pg_temp
AS $$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_claim public.expense_claims%ROWTYPE;
BEGIN
  SELECT * INTO v_staff
    FROM public.staff
   WHERE user_id = auth.uid()
     AND COALESCE(is_active, active, true)
   LIMIT 1;

  IF v_staff.id IS NULL
     OR v_staff.role NOT IN ('owner', 'admin')
     OR p_reimbursed_by IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_claim
    FROM public.expense_claims
   WHERE id = p_claim_id
   FOR UPDATE;

  IF v_claim.id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.staff s
        WHERE s.id = v_claim.staff_id
          AND s.business_id = v_staff.business_id
     ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_claim.status <> 'approved' THEN
    RAISE EXCEPTION 'Only approved expense claims can be marked reimbursed' USING ERRCODE = '55000';
  END IF;
  IF NULLIF(BTRIM(p_payment_reference), '') IS NULL THEN
    RAISE EXCEPTION 'An external payment reference is required to record reimbursement' USING ERRCODE = '22023';
  END IF;

  UPDATE public.expense_claims
     SET status = 'reimbursed',
         reimbursed_at = NOW(),
         reimbursed_by = v_staff.id,
         payment_reference = NULLIF(BTRIM(p_payment_reference), ''),
         updated_at = NOW()
   WHERE id = p_claim_id
   RETURNING * INTO v_claim;

  RETURN v_claim;
END;
$$;

REVOKE ALL ON FUNCTION public.approve_expense_claim(UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reject_expense_claim(UUID, UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reimburse_expense_claim(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_expense_claim(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_expense_claim(UUID, UUID, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reimburse_expense_claim(UUID, UUID, TEXT) TO authenticated;
