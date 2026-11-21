-- Complete the expense approval/rejection/reimbursement lifecycle.
-- The UI previously bypassed the existing approve_expense_claim RPC for two
-- transitions, discarded rejection reasons, and updated rows by id alone.
-- These RPCs enforce actor role, tenant ownership, and legal state transitions.

ALTER TABLE public.expense_claims
  ADD COLUMN IF NOT EXISTS rejected_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS rejected_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT;

-- Replace the legacy FOR ALL admin policy. Approval/rejection/reimbursement
-- must only happen through the audited transition RPCs, never direct updates.
DROP POLICY IF EXISTS "Admins can manage all expenses" ON public.expense_claims;
DROP POLICY IF EXISTS "Staff can create own expenses" ON public.expense_claims;
DROP POLICY IF EXISTS "Staff can update own pending expenses" ON public.expense_claims;

DROP POLICY IF EXISTS expense_claims_owner_admin_read ON public.expense_claims;
DROP POLICY IF EXISTS expense_claims_staff_create_own ON public.expense_claims;
DROP POLICY IF EXISTS expense_claims_staff_update_own_draft ON public.expense_claims;

CREATE POLICY expense_claims_owner_admin_read
  ON public.expense_claims FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND s.business_id = expense_claims.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
       AND s.role IN ('owner', 'admin')
  ));

CREATE POLICY expense_claims_staff_read_own
  ON public.expense_claims FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.id = expense_claims.staff_id
       AND s.user_id = auth.uid()
       AND s.business_id = expense_claims.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
  ));

CREATE POLICY expense_claims_staff_create_own
  ON public.expense_claims FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.id = expense_claims.staff_id
       AND s.user_id = auth.uid()
       AND s.business_id = expense_claims.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
  ));

CREATE POLICY expense_claims_staff_update_own_draft
  ON public.expense_claims FOR UPDATE TO authenticated
  USING (
    status = 'draft'
    AND EXISTS (
      SELECT 1 FROM public.staff s
       WHERE s.id = expense_claims.staff_id
         AND s.user_id = auth.uid()
         AND s.business_id = expense_claims.business_id
         AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
    )
  )
  WITH CHECK (
    status = 'draft'
    AND EXISTS (
      SELECT 1 FROM public.staff s
       WHERE s.id = expense_claims.staff_id
         AND s.user_id = auth.uid()
         AND s.business_id = expense_claims.business_id
         AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
    )
  );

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
  v_target_business_id UUID;
  v_actor_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  -- Resolve the claim's tenant before selecting the acting membership.
  -- Never let an arbitrary first membership determine the approval role.
  SELECT * INTO v_claim
    FROM public.expense_claims
   WHERE id = p_claim_id
   FOR UPDATE;

  IF v_claim.id IS NULL THEN
    RAISE EXCEPTION 'Expense claim not found' USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_target_business_id
    FROM public.staff s
   WHERE s.id = v_claim.staff_id;

  IF v_target_business_id IS NULL
     OR (v_claim.business_id IS NOT NULL
         AND v_claim.business_id IS DISTINCT FROM v_target_business_id) THEN
    RAISE EXCEPTION 'Expense claim tenant does not match its employee' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_target_business_id
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one active approver membership is required in the claim business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_staff
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_target_business_id
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true)
   FOR UPDATE;

  IF v_staff.id IS NULL
     OR v_staff.role NOT IN ('owner', 'admin')
     OR p_approved_by IS DISTINCT FROM v_staff.id THEN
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
  v_target_business_id UUID;
  v_actor_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF NULLIF(BTRIM(p_comments), '') IS NULL THEN
    RAISE EXCEPTION 'A rejection reason is required' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_claim
    FROM public.expense_claims
   WHERE id = p_claim_id
   FOR UPDATE;
  IF v_claim.id IS NULL THEN
    RAISE EXCEPTION 'Expense claim not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT s.business_id INTO v_target_business_id
    FROM public.staff s
   WHERE s.id = v_claim.staff_id;
  IF v_target_business_id IS NULL
     OR (v_claim.business_id IS NOT NULL AND v_claim.business_id IS DISTINCT FROM v_target_business_id) THEN
    RAISE EXCEPTION 'Expense claim tenant does not match its employee' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_target_business_id
     AND COALESCE(is_active, true)
     AND COALESCE(active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one active approver membership is required in the claim business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_staff
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_target_business_id
     AND COALESCE(is_active, true)
     AND COALESCE(active, true)
   FOR UPDATE;

  IF v_staff.id IS NULL
     OR v_staff.role NOT IN ('owner', 'admin')
     OR p_rejected_by IS DISTINCT FROM v_staff.id THEN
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
  v_target_business_id UUID;
  v_actor_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_claim
    FROM public.expense_claims
   WHERE id = p_claim_id
   FOR UPDATE;
  IF v_claim.id IS NULL THEN
    RAISE EXCEPTION 'Expense claim not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT s.business_id INTO v_target_business_id
    FROM public.staff s
   WHERE s.id = v_claim.staff_id;
  IF v_target_business_id IS NULL
     OR (v_claim.business_id IS NOT NULL AND v_claim.business_id IS DISTINCT FROM v_target_business_id) THEN
    RAISE EXCEPTION 'Expense claim tenant does not match its employee' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_target_business_id
     AND COALESCE(is_active, true)
     AND COALESCE(active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one active approver membership is required in the claim business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_staff
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_target_business_id
     AND COALESCE(is_active, true)
     AND COALESCE(active, true)
   FOR UPDATE;

  IF v_staff.id IS NULL
     OR v_staff.role NOT IN ('owner', 'admin')
     OR p_reimbursed_by IS DISTINCT FROM v_staff.id THEN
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


-- Defense in depth for the legacy approve_expense_claim RPC. A later migration
-- may replace that function body; this trigger keeps state transitions legal
-- and binds the audit actor to the claim's owning business regardless.
CREATE OR REPLACE FUNCTION public.guard_expense_claim_transition()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO public, auth, pg_temp
AS $$
DECLARE
  v_target_business_id UUID;
  v_actor public.staff%ROWTYPE;
  v_actor_count INTEGER;
BEGIN
  IF NEW.business_id IS DISTINCT FROM OLD.business_id
     OR NEW.staff_id IS DISTINCT FROM OLD.staff_id THEN
    RAISE EXCEPTION 'Expense claim tenant identity is immutable' USING ERRCODE = '42501';
  END IF;

  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
    IF OLD.status = 'approved' THEN
      RAISE EXCEPTION 'Only pending expense claims can be approved' USING ERRCODE = '55000';
    END IF;
    IF NEW.approved_by IS DISTINCT FROM OLD.approved_by
       OR NEW.approved_at IS DISTINCT FROM OLD.approved_at
       OR NEW.approver_comments IS DISTINCT FROM OLD.approver_comments
       OR NEW.rejected_by IS DISTINCT FROM OLD.rejected_by
       OR NEW.rejected_at IS DISTINCT FROM OLD.rejected_at
       OR NEW.rejection_reason IS DISTINCT FROM OLD.rejection_reason
       OR NEW.reimbursed_by IS DISTINCT FROM OLD.reimbursed_by
       OR NEW.reimbursed_at IS DISTINCT FROM OLD.reimbursed_at
       OR NEW.payment_reference IS DISTINCT FROM OLD.payment_reference THEN
      IF OLD.status = 'approved' AND (
        NEW.approved_by IS DISTINCT FROM OLD.approved_by
        OR NEW.approved_at IS DISTINCT FROM OLD.approved_at
        OR NEW.approver_comments IS DISTINCT FROM OLD.approver_comments
      ) THEN
        RAISE EXCEPTION 'Only pending expense claims can be approved' USING ERRCODE = '55000';
      END IF;
      RAISE EXCEPTION 'Expense audit fields can only change during a legal state transition'
        USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_target_business_id
    FROM public.staff s
   WHERE s.id = OLD.staff_id;
  IF v_target_business_id IS NULL
     OR (OLD.business_id IS NOT NULL AND OLD.business_id IS DISTINCT FROM v_target_business_id) THEN
    RAISE EXCEPTION 'Expense claim tenant identity is immutable' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_target_business_id
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one active actor membership is required in the claim business'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_target_business_id
     AND COALESCE(s.is_active, true)
     AND COALESCE(s.active, true)
   FOR UPDATE;

  IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Only an owner or admin may transition an expense claim'
      USING ERRCODE = '42501';
  END IF;

  IF OLD.status = 'pending' AND NEW.status = 'approved' THEN
    IF NEW.approved_by IS DISTINCT FROM v_actor.id
       OR NEW.approved_at IS NULL THEN
      RAISE EXCEPTION 'Approval audit actor is invalid' USING ERRCODE = '42501';
    END IF;
  ELSIF OLD.status = 'pending' AND NEW.status = 'rejected' THEN
    IF NEW.rejected_by IS DISTINCT FROM v_actor.id
       OR NEW.rejected_at IS NULL
       OR NULLIF(BTRIM(NEW.rejection_reason), '') IS NULL THEN
      RAISE EXCEPTION 'Rejection audit data is incomplete' USING ERRCODE = '42501';
    END IF;
  ELSIF OLD.status = 'approved' AND NEW.status = 'reimbursed' THEN
    IF NEW.reimbursed_by IS DISTINCT FROM v_actor.id
       OR NEW.reimbursed_at IS NULL
       OR NULLIF(BTRIM(NEW.payment_reference), '') IS NULL THEN
      RAISE EXCEPTION 'Reimbursement requires actor, timestamp and external payment evidence'
        USING ERRCODE = '22023';
    END IF;
  ELSE
    RAISE EXCEPTION 'Illegal expense claim transition: % -> %', OLD.status, NEW.status
      USING ERRCODE = '55000';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_expense_claim_transition() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS expense_claim_transition_guard ON public.expense_claims;
CREATE TRIGGER expense_claim_transition_guard
BEFORE UPDATE OF status, approved_by, approved_at, approver_comments,
                 rejected_by, rejected_at, rejection_reason,
                 reimbursed_by, reimbursed_at, payment_reference,
                 business_id, staff_id
ON public.expense_claims
FOR EACH ROW
EXECUTE FUNCTION public.guard_expense_claim_transition();
