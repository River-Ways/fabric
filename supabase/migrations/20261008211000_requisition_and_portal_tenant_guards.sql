-- Tenant guards for the requisition approval path and the customer-portal mint.
--
-- These three functions are SECURITY DEFINER, granted to `anon` by the 998
-- blanket grant, and perform writes without checking that the caller belongs
-- to the business the row belongs to. SECURITY DEFINER bypasses RLS, so the
-- table policies do not cover them. Confirmed by exploit on a replayed
-- database, with an attacker who is an owner of tenant A and nothing in
-- tenant B:
--
--   approve_requisition(<tenant-B requisition>)  -> status 'approved',
--       approved_amount 500000, an approval_decisions audit row written
--   deny_requisition(<tenant-B requisition>)     -> status 'denied'
--   create_portal_session(<tenant-B invitation>) -> a valid portal session
--       token for tenant B's customer, which verify_portal_session then
--       exchanges for that customer's portal permissions
--
-- WHY THE EXISTING CLOSURE MISSED THESE
--   zz_rpc_tenant_guards_closure covers SECURITY DEFINER functions that take a
--   `p_business_id` parameter. These take a row id (requisition_id,
--   invitation_id) and derive the business from the row, so they were never in
--   scope. The sibling approvers that were later rewritten
--   (approve_expense_claim, approve_leave_request) resolve the caller's staff
--   row and assert the target row shares that business -- this applies the same
--   shape to the ones that were left behind.
--
-- `deny_requisition` was reported as guarded by a naive scan for `auth.uid()`,
-- which it does call -- to resolve the actor, not to authorize it. Resolving an
-- actor is not an authorization check; the scan must look for the comparison.

-- --------------------------------------------------------------------------
-- approve_requisition
-- --------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.approve_requisition(
  p_requisition_id UUID,
  p_amount_approved NUMERIC DEFAULT NULL,
  p_comments TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_req RECORD;
  v_staff RECORD;
  v_level INTEGER;
BEGIN
  SELECT id, business_id, role INTO v_staff
  FROM public.staff
  WHERE user_id = auth.uid() AND COALESCE(is_active, active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_req FROM public.requisitions WHERE id = p_requisition_id FOR UPDATE;

  IF v_req.id IS NULL THEN
    RAISE EXCEPTION 'Requisition not found' USING ERRCODE = 'P0002';
  END IF;

  -- The approver must belong to the requisition's business and hold a role
  -- that may approve.
  IF v_req.business_id IS DISTINCT FROM v_staff.business_id
     OR v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  v_level := COALESCE(v_req.current_approval_level, 0) + 1;

  INSERT INTO public.approval_decisions (
    requisition_id, approver_id, level, decision, amount_approved, comments
  )
  VALUES (p_requisition_id, v_staff.id, v_level, 'approved', p_amount_approved, p_comments);

  UPDATE public.requisitions
  SET status = 'approved',
      approved_amount = COALESCE(p_amount_approved, amount),
      current_approval_level = v_level,
      resolved_at = NOW(),
      updated_at = NOW()
  WHERE id = p_requisition_id;

  INSERT INTO public.approval_workflow_log (requisition_id, action, actor_id, actor_type, details)
  VALUES (p_requisition_id, 'approved', v_staff.id, 'staff',
          jsonb_build_object('level', v_level, 'amount', p_amount_approved));

  INSERT INTO public.requisition_follow_ups (
    requisition_id, target_id, target_type, type, subject, message
  )
  SELECT p_requisition_id, v_req.requester_id, 'requester', 'approval_notification',
         'Your requisition has been approved',
         'Good news! Your requisition "' || v_req.title || '" has been approved.'
  FROM public.requisitions WHERE id = p_requisition_id;
END;
$fn$;

-- --------------------------------------------------------------------------
-- deny_requisition
-- --------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.deny_requisition(
  p_requisition_id UUID,
  p_denial_reason TEXT DEFAULT NULL,
  p_denial_notes TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_req RECORD;
  v_staff RECORD;
BEGIN
  SELECT id, business_id, role INTO v_staff
  FROM public.staff
  WHERE user_id = auth.uid() AND COALESCE(is_active, active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_req FROM public.requisitions WHERE id = p_requisition_id FOR UPDATE;

  IF v_req.id IS NULL THEN
    RAISE EXCEPTION 'Requisition not found' USING ERRCODE = 'P0002';
  END IF;

  IF v_req.business_id IS DISTINCT FROM v_staff.business_id
     OR v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.approval_decisions (
    requisition_id, approver_id, level, decision, comments
  )
  VALUES (
    p_requisition_id, v_staff.id,
    COALESCE(v_req.current_approval_level, 0) + 1,
    'denied',
    p_denial_notes
  );

  UPDATE public.requisitions
  SET status = 'denied',
      denial_reason = p_denial_reason,
      denial_notes = p_denial_notes,
      denied_by = v_staff.id,
      denied_at = NOW(),
      resolved_at = NOW(),
      updated_at = NOW()
  WHERE id = p_requisition_id;

  INSERT INTO public.approval_workflow_log (requisition_id, action, actor_id, actor_type, details)
  VALUES (p_requisition_id, 'denied', v_staff.id, 'staff',
          jsonb_build_object('reason', p_denial_reason));

  INSERT INTO public.requisition_follow_ups (
    requisition_id, target_id, target_type, type, subject, message
  )
  SELECT p_requisition_id, v_req.requester_id, 'requester', 'approval_notification',
         'Your requisition was not approved',
         'Your requisition "' || v_req.title || '" was not approved.'
  FROM public.requisitions WHERE id = p_requisition_id;
END;
$fn$;

-- --------------------------------------------------------------------------
-- create_portal_session
--
-- Minting a session token for an invitation is a staff action. The caller must
-- be a member of the invitation's business; otherwise an outsider can mint a
-- working portal token for another tenant's customer.
-- --------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_portal_session(p_invitation_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_token TEXT;
  v_business_id UUID;
  v_status TEXT;
BEGIN
  SELECT business_id, status INTO v_business_id, v_status
  FROM public.portal_invitations
  WHERE id = p_invitation_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Invitation not found' USING ERRCODE = 'P0002';
  END IF;

  -- Browser sessions must be a member of the invitation's business.
  IF (COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub') IS NOT NULL THEN
    PERFORM 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = v_business_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_status IS DISTINCT FROM 'pending' AND v_status IS DISTINCT FROM 'accepted' THEN
    RAISE EXCEPTION 'Invitation is not active' USING ERRCODE = '22023';
  END IF;

  v_token := encode(gen_random_bytes(32), 'hex');

  INSERT INTO public.portal_sessions (invitation_id, token)
  VALUES (p_invitation_id, v_token);

  RETURN v_token;
END;
$fn$;

-- None of these are pre-auth RPCs. The 998 blanket grant must not reach them.
REVOKE ALL ON FUNCTION public.approve_requisition(UUID, NUMERIC, TEXT) FROM anon, PUBLIC;
REVOKE ALL ON FUNCTION public.deny_requisition(UUID, TEXT, TEXT) FROM anon, PUBLIC;
REVOKE ALL ON FUNCTION public.create_portal_session(UUID) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.approve_requisition(UUID, NUMERIC, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.deny_requisition(UUID, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_portal_session(UUID) TO authenticated;

COMMENT ON FUNCTION public.approve_requisition(UUID, NUMERIC, TEXT) IS
  'Approves a requisition. Requires owner/admin/manager in the requisition''s business.';
COMMENT ON FUNCTION public.deny_requisition(UUID, TEXT, TEXT) IS
  'Denies a requisition. Requires owner/admin/manager in the requisition''s business.';
COMMENT ON FUNCTION public.create_portal_session(UUID) IS
  'Mints a customer-portal session token. Requires membership of the invitation''s business.';
