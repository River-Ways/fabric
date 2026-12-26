-- RED TEAM REGRESSION — requisition approval and customer-portal mint
--
-- approve_requisition, deny_requisition and create_portal_session are SECURITY
-- DEFINER, reachable by `anon` via the 998 blanket grant, and take a row id
-- rather than a p_business_id. The tenant closure only covers functions with a
-- p_business_id parameter, so none of these were in scope and none checked
-- that the caller belonged to the row's business.
--
-- Confirmed by exploit before the fix: an owner of tenant A could approve a
-- tenant-B requisition (status -> approved, amount 500000, audit row written),
-- deny it, and mint a working portal session token for tenant B's customer.
--
-- This suite asserts the boundary behaviourally and also asserts the
-- legitimate paths still work, so a guard that simply refuses everything
-- cannot pass.

DO $suite$
DECLARE
  v_a_business UUID := '11111111-1111-1111-1111-111111111111';
  v_b_business UUID := '22222222-2222-2222-2222-222222222222';
  v_a_org      UUID := '33333333-3333-3333-3333-333333333333';
  v_b_org      UUID := '44444444-4444-4444-4444-444444444444';
  v_a_user     UUID := 'aaaaaaaa-0000-0000-0000-00000000000a';
  v_b_user     UUID := 'bbbbbbbb-0000-0000-0000-00000000000b';
  v_b_mgr_user UUID := 'cccccccc-0000-0000-0000-00000000000c';
  v_a_staff    UUID := 'aaaa0000-0000-0000-0000-0000000000a1';
  v_b_staff    UUID := 'bbbb0000-0000-0000-0000-0000000000b1';
  v_b_mgr      UUID := 'cccc0000-0000-0000-0000-0000000000c1';
  v_req        UUID := 'eeee0000-0000-0000-0000-0000000000e1';
  v_inv        UUID := 'ffff0000-0000-0000-0000-0000000000f1';
  v_status     TEXT;
  v_amount     NUMERIC;
  v_blocked    BOOLEAN;
  v_token      TEXT;
  v_alert_history_update_qual TEXT;
  v_alert_history_update_check TEXT;
BEGIN
  -- Portal sessions contain bearer tokens and are server-only. No client role
  -- may read or mutate the table directly; access is through token-checking RPCs.
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'portal_sessions'
  ) THEN
    RAISE EXCEPTION 'FAIL: portal_sessions has a client-visible RLS policy';
  END IF;
  IF NOT COALESCE((SELECT relrowsecurity FROM pg_class WHERE oid = 'public.portal_sessions'::regclass), FALSE) THEN
    RAISE EXCEPTION 'FAIL: portal_sessions RLS is not enabled';
  END IF;
  IF has_table_privilege('anon', 'public.portal_sessions', 'SELECT')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'SELECT')
     OR has_table_privilege('anon', 'public.portal_sessions', 'INSERT')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'INSERT')
     OR has_table_privilege('anon', 'public.portal_sessions', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'UPDATE')
     OR has_table_privilege('anon', 'public.portal_sessions', 'DELETE')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: portal_sessions grants direct client access';
  END IF;

  -- Invitation rows remain listable/deletable by their own business, but
  -- token/expiry writes must go through the guarded RPCs.
  IF has_table_privilege('anon', 'public.portal_invitations', 'SELECT')
     OR has_table_privilege('anon', 'public.portal_invitations', 'INSERT')
     OR has_table_privilege('anon', 'public.portal_invitations', 'UPDATE')
     OR has_table_privilege('anon', 'public.portal_invitations', 'DELETE')
     OR has_table_privilege('authenticated', 'public.portal_invitations', 'INSERT')
     OR has_table_privilege('authenticated', 'public.portal_invitations', 'UPDATE')
     OR NOT has_table_privilege('authenticated', 'public.portal_invitations', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.portal_invitations', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: portal_invitations direct grants do not match the least-privilege contract';
  END IF;

  -- Alert history updates must be scoped through the owning business's alert
  -- rules, not the former unconditional USING (TRUE) policy.
  SELECT qual, with_check
    INTO v_alert_history_update_qual, v_alert_history_update_check
  FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'alert_history'
    AND policyname = 'Alert history update' AND cmd = 'UPDATE'
    AND 'authenticated' = ANY(roles) AND NOT ('public' = ANY(roles));
  IF v_alert_history_update_qual IS NULL
     OR lower(btrim(v_alert_history_update_qual)) = 'true'
     OR position('alert_rules' in v_alert_history_update_qual) = 0
     OR position('get_current_staff' in v_alert_history_update_qual) = 0
     OR v_alert_history_update_check IS NULL
     OR position('alert_rules' in v_alert_history_update_check) = 0
     OR position('get_current_staff' in v_alert_history_update_check) = 0 THEN
    RAISE EXCEPTION 'FAIL: alert_history UPDATE policy is not authenticated and business-scoped for both USING and WITH CHECK';
  END IF;

  -- --------------------------------------------------- anon must not reach these
  IF has_function_privilege('anon', 'public.approve_requisition(uuid,numeric,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.deny_requisition(uuid,text,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_portal_session(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute a requisition/portal writer';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.approve_requisition(uuid,numeric,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost approve_requisition';
  END IF;

  -- ------------------------------------------------------------------ fixtures
  DELETE FROM public.approval_decisions WHERE requisition_id = v_req;
  DELETE FROM public.requisitions WHERE id = v_req;
  DELETE FROM public.portal_sessions WHERE invitation_id = v_inv;
  DELETE FROM public.portal_invitations WHERE id = v_inv;
  DELETE FROM public.staff WHERE id IN (v_a_staff, v_b_staff, v_b_mgr);
  DELETE FROM public.businesses WHERE id IN (v_a_business, v_b_business);
  DELETE FROM auth.users WHERE id IN (v_a_user, v_b_user, v_b_mgr_user);
  DELETE FROM public.organizations WHERE id IN (v_a_org, v_b_org);

  INSERT INTO public.organizations (id, name) VALUES (v_a_org, 'Req Guard A'), (v_b_org, 'Req Guard B');
  INSERT INTO public.businesses (id, name, organization_id)
    VALUES (v_a_business, 'Req Tenant A', v_a_org), (v_b_business, 'Req Tenant B', v_b_org);
  INSERT INTO auth.users (id, email)
    VALUES (v_a_user, 'req-a@test.invalid'), (v_b_user, 'req-b@test.invalid'), (v_b_mgr_user, 'req-bm@test.invalid');
  INSERT INTO public.staff (id, business_id, user_id, email, name, role, active)
    VALUES (v_a_staff, v_a_business, v_a_user, 'req-a@test.invalid', 'A Owner', 'owner', true),
           (v_b_staff, v_b_business, v_b_user, 'req-b@test.invalid', 'B Requester', 'staff', true),
           (v_b_mgr, v_b_business, v_b_mgr_user, 'req-bm@test.invalid', 'B Manager', 'manager', true);
  INSERT INTO public.requisitions (id, business_id, requester_id, title, amount, status)
    VALUES (v_req, v_b_business, v_b_staff, 'Tenant B laptop', 500000, 'pending_approval');
  INSERT INTO public.portal_invitations (id, business_id, email, name, token, status)
    VALUES (v_inv, v_b_business, 'cust@b.test.invalid', 'B Customer', 'inv-b-token', 'pending');

  -- ------------------------------------- A: outsider approves tenant-B requisition
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_a_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.approve_requisition(v_req, 500000, 'rubber-stamped');
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: outsider approved another tenant''s requisition';
  END IF;

  SELECT status, approved_amount INTO v_status, v_amount
  FROM public.requisitions WHERE id = v_req;
  IF v_status <> 'pending_approval' OR v_amount IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: requisition mutated by outsider (status=%, amount=%)', v_status, v_amount;
  END IF;
  IF EXISTS (SELECT 1 FROM public.approval_decisions WHERE requisition_id = v_req) THEN
    RAISE EXCEPTION 'FAIL: outsider wrote an approval_decisions audit row';
  END IF;

  -- ---------------------------------------- B: outsider denies tenant-B requisition
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_a_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.deny_requisition(v_req, 'x', 'y');
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: outsider denied another tenant''s requisition';
  END IF;

  -- --------------------------- C: outsider mints tenant-B customer portal session
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_a_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    v_token := public.create_portal_session(v_inv);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: outsider minted a portal session for another tenant';
  END IF;
  IF EXISTS (SELECT 1 FROM public.portal_sessions WHERE invitation_id = v_inv) THEN
    RAISE EXCEPTION 'FAIL: portal session row written by outsider';
  END IF;

  -- ------------------- D: the tenant's own manager can still approve (no over-block)
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_mgr_user)::text, false);
  SET LOCAL ROLE authenticated;
  PERFORM public.approve_requisition(v_req, 500000, 'ok');
  RESET ROLE;

  SELECT status, approved_amount INTO v_status, v_amount
  FROM public.requisitions WHERE id = v_req;
  IF v_status <> 'approved' OR v_amount <> 500000 THEN
    RAISE EXCEPTION 'FAIL: legitimate approval did not persist (status=%, amount=%)', v_status, v_amount;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.approval_decisions WHERE requisition_id = v_req) THEN
    RAISE EXCEPTION 'FAIL: legitimate approval did not write an audit row';
  END IF;

  -- ------------------- E: the tenant's own member can still mint a portal session
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_token := public.create_portal_session(v_inv);
  RESET ROLE;
  IF v_token IS NULL THEN
    RAISE EXCEPTION 'FAIL: legitimate portal session mint returned nothing';
  END IF;

  -- ------------------- F: an approval must be attributable to a real actor
  --
  -- With no JWT there is no staff row, so there is no one to record as the
  -- approver. Refusing is the correct behaviour and matches the canonical
  -- siblings approve_expense_claim / approve_leave_request, which also resolve
  -- the actor via auth.uid(). Allowing it would write a decision with a NULL
  -- approver -- an approval nobody made.
  PERFORM set_config('request.jwt.claims', '', false);
  DELETE FROM public.approval_decisions WHERE requisition_id = v_req;
  UPDATE public.requisitions SET status = 'pending_approval', approved_amount = NULL WHERE id = v_req;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.approve_requisition(v_req, 100, 'server');
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: approval succeeded with no attributable actor';
  END IF;
  SELECT status INTO v_status FROM public.requisitions WHERE id = v_req;
  IF v_status <> 'pending_approval' THEN
    RAISE EXCEPTION 'FAIL: unattributable approval mutated the requisition (status=%)', v_status;
  END IF;

  -- ------------------- G: the portal mint must still work server-side
  --
  -- Unlike an approval, minting a portal session is a machine action: an edge
  -- function running as the service role issues these for customers. It must
  -- stay callable with no JWT, otherwise the customer portal breaks.
  PERFORM set_config('request.jwt.claims', '', false);
  DELETE FROM public.portal_sessions WHERE invitation_id = v_inv;
  v_token := public.create_portal_session(v_inv);
  IF v_token IS NULL THEN
    RAISE EXCEPTION 'FAIL: server-side portal mint was blocked (customer portal would break)';
  END IF;

  -- ------------------------------------------------------------------ teardown
  DELETE FROM public.approval_decisions WHERE requisition_id = v_req;
  DELETE FROM public.requisitions WHERE id = v_req;
  DELETE FROM public.portal_sessions WHERE invitation_id = v_inv;
  DELETE FROM public.portal_invitations WHERE id = v_inv;
  DELETE FROM public.staff WHERE id IN (v_a_staff, v_b_staff, v_b_mgr);
  DELETE FROM public.businesses WHERE id IN (v_a_business, v_b_business);
  DELETE FROM auth.users WHERE id IN (v_a_user, v_b_user, v_b_mgr_user);
  DELETE FROM public.organizations WHERE id IN (v_a_org, v_b_org);

  RAISE NOTICE 'REQUISITION + PORTAL TENANT GUARD SUITE PASS';
END
$suite$;
