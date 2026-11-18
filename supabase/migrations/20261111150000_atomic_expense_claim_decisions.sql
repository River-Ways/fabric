-- Expense-claim decisions must be authorized, serialized and audited in one transaction.
-- This migration is additive and is not applied to any database by this change.

CREATE TABLE IF NOT EXISTS public.expense_claim_actions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  claim_id UUID NOT NULL REFERENCES public.expense_claims(id) ON DELETE CASCADE,
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  claimant_staff_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  actor_id UUID NOT NULL REFERENCES public.staff(id) ON DELETE RESTRICT,
  previous_status TEXT NOT NULL,
  decision TEXT NOT NULL CHECK (decision IN ('approved', 'rejected')),
  reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_expense_claim_actions_business_created
  ON public.expense_claim_actions(business_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_expense_claim_actions_claim_created
  ON public.expense_claim_actions(claim_id, created_at DESC);

ALTER TABLE public.expense_claim_actions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS expense_claim_actions_select_active_member
  ON public.expense_claim_actions;
CREATE POLICY expense_claim_actions_select_authorized
  ON public.expense_claim_actions FOR SELECT
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = expense_claim_actions.business_id
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
      AND (s.role IN ('owner', 'admin', 'manager') OR expense_claim_actions.claimant_staff_id = s.id)
  ));
REVOKE ALL ON public.expense_claim_actions FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.expense_claim_actions TO authenticated;

CREATE OR REPLACE FUNCTION public.decide_expense_claim(
  p_claim_id UUID,
  p_decision TEXT,
  p_reason TEXT DEFAULT NULL
)
RETURNS TABLE (claim_id UUID, status TEXT, decided_by UUID, decided_at TIMESTAMPTZ)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor_id UUID;
  v_actor_role TEXT;
  v_reason TEXT;
  v_decided_at TIMESTAMPTZ := now();
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Decision must be approve or reject';
  END IF;
  v_reason := NULLIF(BTRIM(COALESCE(p_reason, '')), '');
  IF p_decision = 'reject' AND v_reason IS NULL THEN
    RAISE EXCEPTION 'A rejection reason is required';
  END IF;

  SELECT ec.* INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Expense claim not found'; END IF;
  IF v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Expense claim is no longer pending';
  END IF;

  SELECT s.id, s.role INTO v_actor_id, v_actor_role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_claim.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'You are not an active member of this expense-claim business';
  END IF;
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can decide expense claims';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.staff claimant
    WHERE claimant.id = v_claim.staff_id AND claimant.user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'You cannot approve or reject your own expense claim';
  END IF;

  INSERT INTO public.expense_claim_actions (
    claim_id, business_id, claimant_staff_id, actor_id, previous_status, decision, reason, created_at
  ) VALUES (
    v_claim.id, v_claim.business_id, v_claim.staff_id, v_actor_id, v_claim.status,
    CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,
    v_reason, v_decided_at
  );

  UPDATE public.expense_claims
  SET status = CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,
      approved_by = v_actor_id,
      approved_at = v_decided_at,
      rejection_reason = CASE WHEN p_decision = 'reject' THEN v_reason ELSE NULL END
  WHERE id = v_claim.id;

  RETURN QUERY SELECT v_claim.id,
    CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,
    v_actor_id, v_decided_at;
END;
$$;

REVOKE ALL ON FUNCTION public.decide_expense_claim(UUID, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_expense_claim(UUID, TEXT, TEXT)
  TO authenticated;

-- Preserve the legacy RPC contract without preserving its weaker write path.
-- Older clients are routed through the same pending/self-approval/audit guards.
CREATE OR REPLACE FUNCTION public.approve_expense_claim(
  p_claim_id UUID,
  p_approved_by UUID,
  p_comments TEXT DEFAULT NULL
)
RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT ec.* INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Expense claim not found';
  END IF;

  SELECT s.id INTO v_actor_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_claim.business_id
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor_id IS NULL OR p_approved_by IS DISTINCT FROM v_actor_id THEN
    RAISE EXCEPTION 'Not authorized to approve this expense claim' USING ERRCODE = '42501';
  END IF;

  PERFORM public.decide_expense_claim(p_claim_id, 'approve', p_comments);
  UPDATE public.expense_claims
  SET approver_comments = NULLIF(BTRIM(COALESCE(p_comments, '')), '')
  WHERE id = p_claim_id;

  SELECT ec.* INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id;
  RETURN v_claim;
END;
$$;

REVOKE ALL ON FUNCTION public.approve_expense_claim(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_expense_claim(UUID, UUID, TEXT) TO authenticated;

-- Keep claim visibility limited to the claimant and active finance approvers.
DROP POLICY IF EXISTS "Admins can manage all expenses" ON public.expense_claims;
CREATE POLICY expense_claims_select_finance_approvers
  ON public.expense_claims FOR SELECT
  USING (EXISTS (
    SELECT 1 FROM public.staff approver
    WHERE approver.user_id = auth.uid()
      AND approver.business_id = expense_claims.business_id
      AND approver.role IN ('owner', 'admin', 'manager')
      AND COALESCE(approver.active, TRUE) = TRUE
      AND COALESCE(approver.is_active, TRUE) = TRUE
  ));

-- Authenticated clients may submit and read claims, but every claim state
-- transition must pass through a SECURITY DEFINER workflow with actor checks.
REVOKE INSERT, UPDATE, DELETE ON public.expense_claims FROM PUBLIC, anon, authenticated;
