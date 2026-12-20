-- Caller-authorized, tenant-scoped expense claim lifecycle.
-- Keep approval, rejection, and reimbursement transitions inside the database;
-- client-side role checks are presentation only and never grant authority.

BEGIN;

CREATE OR REPLACE FUNCTION public.approve_expense_claim(
  p_claim_id uuid,
  p_approved_by uuid,
  p_comments text DEFAULT NULL
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_claim public.expense_claims%ROWTYPE;
  v_business_id uuid;
  v_requester_business_id uuid;
  v_actor_count integer;
BEGIN
  IF auth.uid() IS NULL OR p_claim_id IS NULL THEN
    RAISE EXCEPTION 'Invalid expense approval request' USING ERRCODE = '22023';
  END IF;

  SELECT ec.business_id, requester.business_id
    INTO v_business_id, v_requester_business_id
    FROM public.expense_claims ec
    JOIN public.staff requester ON requester.id = ec.staff_id
   WHERE ec.id = p_claim_id;

  IF NOT FOUND OR v_business_id IS NULL
     OR v_requester_business_id IS DISTINCT FROM v_business_id THEN
    RAISE EXCEPTION 'Expense claim is not available' USING ERRCODE = 'P0002';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE)
   FOR UPDATE;

  IF v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager')
     OR p_approved_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_claim
    FROM public.expense_claims ec
   WHERE ec.id = p_claim_id
     AND ec.business_id = v_business_id
   FOR UPDATE;

  IF v_claim.id IS NULL OR v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Expense claim is not pending' USING ERRCODE = '40001';
  END IF;

  UPDATE public.expense_claims
     SET status = 'approved',
         approved_by = v_actor.id,
         approved_at = NOW(),
         approver_comments = NULLIF(BTRIM(p_comments), ''),
         updated_at = NOW()
   WHERE id = p_claim_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_expense_claim(
  p_claim_id uuid,
  p_rejected_by uuid,
  p_rejection_reason text
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_claim public.expense_claims%ROWTYPE;
  v_business_id uuid;
  v_requester_business_id uuid;
  v_actor_count integer;
BEGIN
  IF auth.uid() IS NULL OR p_claim_id IS NULL
     OR NULLIF(BTRIM(p_rejection_reason), '') IS NULL THEN
    RAISE EXCEPTION 'Invalid expense rejection request' USING ERRCODE = '22023';
  END IF;

  SELECT ec.business_id, requester.business_id
    INTO v_business_id, v_requester_business_id
    FROM public.expense_claims ec
    JOIN public.staff requester ON requester.id = ec.staff_id
   WHERE ec.id = p_claim_id;

  IF NOT FOUND OR v_business_id IS NULL
     OR v_requester_business_id IS DISTINCT FROM v_business_id THEN
    RAISE EXCEPTION 'Expense claim is not available' USING ERRCODE = 'P0002';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE)
   FOR UPDATE;

  IF v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager')
     OR p_rejected_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_claim
    FROM public.expense_claims ec
   WHERE ec.id = p_claim_id
     AND ec.business_id = v_business_id
   FOR UPDATE;

  IF v_claim.id IS NULL OR v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Expense claim is not pending' USING ERRCODE = '40001';
  END IF;

  UPDATE public.expense_claims
     SET status = 'rejected',
         approved_by = v_actor.id,
         approved_at = NOW(),
         approver_comments = BTRIM(p_rejection_reason),
         updated_at = NOW()
   WHERE id = p_claim_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.mark_expense_claim_reimbursed(
  p_claim_id uuid,
  p_reimbursed_by uuid
) RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_claim public.expense_claims%ROWTYPE;
  v_business_id uuid;
  v_requester_business_id uuid;
  v_actor_count integer;
BEGIN
  IF auth.uid() IS NULL OR p_claim_id IS NULL THEN
    RAISE EXCEPTION 'Invalid reimbursement request' USING ERRCODE = '22023';
  END IF;

  SELECT ec.business_id, requester.business_id
    INTO v_business_id, v_requester_business_id
    FROM public.expense_claims ec
    JOIN public.staff requester ON requester.id = ec.staff_id
   WHERE ec.id = p_claim_id;

  IF NOT FOUND OR v_business_id IS NULL
     OR v_requester_business_id IS DISTINCT FROM v_business_id THEN
    RAISE EXCEPTION 'Expense claim is not available' USING ERRCODE = 'P0002';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE)
   FOR UPDATE;

  IF v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager')
     OR p_reimbursed_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_claim
    FROM public.expense_claims ec
   WHERE ec.id = p_claim_id
     AND ec.business_id = v_business_id
   FOR UPDATE;

  IF v_claim.id IS NULL OR v_claim.status <> 'approved' THEN
    RAISE EXCEPTION 'Only approved expense claims can be reimbursed' USING ERRCODE = '40001';
  END IF;

  UPDATE public.expense_claims
     SET status = 'reimbursed',
         reimbursed_by = v_actor.id,
         reimbursed_at = NOW(),
         updated_at = NOW()
   WHERE id = p_claim_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$$;

REVOKE ALL ON FUNCTION public.approve_expense_claim(uuid, uuid, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.reject_expense_claim(uuid, uuid, text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.mark_expense_claim_reimbursed(uuid, uuid) FROM PUBLIC;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE ALL ON FUNCTION public.approve_expense_claim(uuid, uuid, text) FROM anon;
    REVOKE ALL ON FUNCTION public.reject_expense_claim(uuid, uuid, text) FROM anon;
    REVOKE ALL ON FUNCTION public.mark_expense_claim_reimbursed(uuid, uuid) FROM anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    GRANT EXECUTE ON FUNCTION public.approve_expense_claim(uuid, uuid, text) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.reject_expense_claim(uuid, uuid, text) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.mark_expense_claim_reimbursed(uuid, uuid) TO authenticated;
  END IF;
END;
$$;

COMMENT ON FUNCTION public.approve_expense_claim(uuid, uuid, text) IS
  'Atomically approves a pending expense claim after validating the authenticated actor in the claim business.';
COMMENT ON FUNCTION public.reject_expense_claim(uuid, uuid, text) IS
  'Atomically rejects a pending expense claim with a required reason after validating the actor in the claim business.';
COMMENT ON FUNCTION public.mark_expense_claim_reimbursed(uuid, uuid) IS
  'Atomically marks an approved expense claim reimbursed after validating the actor in the claim business.';

-- RLS tenant scoping alone does not distinguish ordinary staff from approvers.
-- Enforce the state machine at the table boundary as defense in depth, so a
-- direct PostgREST update cannot bypass the guarded RPCs.
CREATE OR REPLACE FUNCTION public.enforce_expense_claim_transition_authorization()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $guard$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_actor_count integer;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
    RETURN NEW;
  END IF;

  -- Trusted server-side jobs may act without an end-user JWT. Anonymous
  -- callers and authenticated callers must pass the business authorization.
  IF auth.uid() IS NULL THEN
    IF auth.role() = 'service_role' THEN
      RETURN NEW;
    END IF;
    RAISE EXCEPTION 'Authenticated business approver required' USING ERRCODE = '42501';
  END IF;

  IF NEW.business_id IS DISTINCT FROM OLD.business_id
     OR NEW.staff_id IS DISTINCT FROM OLD.staff_id
     OR OLD.business_id IS NULL THEN
    RAISE EXCEPTION 'Expense claim ownership cannot change during a decision' USING ERRCODE = '42501';
  END IF;

  IF NOT (
    (OLD.status = 'pending' AND NEW.status IN ('approved', 'rejected'))
    OR (OLD.status = 'approved' AND NEW.status = 'reimbursed')
  ) THEN
    RAISE EXCEPTION 'Invalid expense claim status transition' USING ERRCODE = '40001';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = OLD.business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = OLD.business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE);

  IF v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized to change expense claim status' USING ERRCODE = '42501';
  END IF;

  IF NEW.status IN ('approved', 'rejected')
     AND NEW.approved_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Decision actor does not match authenticated membership' USING ERRCODE = '42501';
  END IF;

  IF NEW.status IN ('approved', 'rejected') AND NEW.approved_at IS NULL THEN
    RAISE EXCEPTION 'Expense decision timestamp is required' USING ERRCODE = '23514';
  END IF;

  IF NEW.status = 'rejected'
     AND NULLIF(BTRIM(NEW.approver_comments), '') IS NULL THEN
    RAISE EXCEPTION 'A rejection reason is required' USING ERRCODE = '23514';
  END IF;

  IF NEW.status = 'reimbursed'
     AND NEW.reimbursed_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Reimbursement actor does not match authenticated membership' USING ERRCODE = '42501';
  END IF;

  IF NEW.status = 'reimbursed' AND NEW.reimbursed_at IS NULL THEN
    RAISE EXCEPTION 'Reimbursement timestamp is required' USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$guard$;

DROP TRIGGER IF EXISTS expense_claims_guard_approval_transition ON public.expense_claims;
CREATE TRIGGER expense_claims_guard_approval_transition
BEFORE UPDATE OF status ON public.expense_claims
FOR EACH ROW
EXECUTE FUNCTION public.enforce_expense_claim_transition_authorization();

REVOKE ALL ON FUNCTION public.enforce_expense_claim_transition_authorization() FROM PUBLIC;

DO $revoke$

BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE ALL ON FUNCTION public.enforce_expense_claim_transition_authorization() FROM anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    REVOKE ALL ON FUNCTION public.enforce_expense_claim_transition_authorization() FROM authenticated;
  END IF;
END;
$revoke$;

COMMIT;
