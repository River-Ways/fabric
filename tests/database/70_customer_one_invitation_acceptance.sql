-- Customer One: invitation acceptance (email delivery out of scope).
--
-- create_invite is TABLE-returning, so it must be consumed as a row set.
-- accept_invite is exercised for real, under role `authenticated`, against a
-- fresh chain.
--
-- Verified: invited identity, workspace, role, member_kind, expiry, reuse
-- prevention, duplicate membership, email binding, authorization to invite,
-- and that the accepted user can actually reach the workspace.
--
-- Self-isolating; verified twice on a freshly cloned database.

\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_org    UUID := '0e700000-0000-4000-8000-000000000001';
  v_biz    UUID := '0e700000-0000-4000-8000-000000000002';
  v_biz2   UUID := '0e700000-0000-4000-8000-000000000003';
  v_owner  UUID := '0e700000-0000-4000-8000-000000000004';
  v_staff  UUID := '0e700000-0000-4000-8000-000000000005';
  v_out    UUID := '0e700000-0000-4000-8000-000000000006';
  v_inv    UUID := '0e700000-0000-4000-8000-000000000007';
  v_inv2   UUID := '0e700000-0000-4000-8000-00000000000b';
  v_os     UUID := '0e700000-0000-4000-8000-000000000008';
  v_ss     UUID := '0e700000-0000-4000-8000-000000000009';
  v_outs   UUID := '0e700000-0000-4000-8000-00000000000a';
  v_invite RECORD;
  v_acc    RECORD;
  v_n      INT;
  v_txt    TEXT;
  v_ok     BOOLEAN;
  v_token  TEXT;
  v_inv_id UUID;
  v_rev    UUID := '0e700000-0000-4000-8000-0000000000d1';
BEGIN
  -- ---------------- self-isolating teardown ----------------
  DELETE FROM public.invites WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.channel_members WHERE staff_id IN (SELECT id FROM public.staff WHERE business_id IN (v_biz, v_biz2));
  DELETE FROM public.notifications WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.staff WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.businesses WHERE id IN (v_biz, v_biz2);
  DELETE FROM public.organizations WHERE id = v_org;
  DELETE FROM auth.users WHERE id IN (v_owner, v_staff, v_out, v_inv, v_inv2, v_rev);

  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Invite Org');
  INSERT INTO auth.users (id, email) VALUES
    (v_owner, 'inv-owner@example.test'),
    (v_staff, 'inv-staff@example.test'),
    (v_out,   'inv-out@example.test'),
    (v_inv,   'invitee@example.test'),
    (v_inv2,  'invitee2@example.test');
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_biz, 'Invite Ltd', v_org), (v_biz2, 'Invite Foreign Ltd', v_org);
  INSERT INTO public.staff (id, business_id, user_id, name, email, role) VALUES
    (v_os,   v_biz,  v_owner, 'Inv Owner', 'inv-owner@example.test', 'owner'),
    (v_ss,   v_biz,  v_staff, 'Inv Staff', 'inv-staff@example.test', 'staff'),
    (v_outs, v_biz2, v_out,   'Inv Out',   'inv-out@example.test',   'owner');

  EXECUTE 'SET LOCAL ROLE authenticated';

  -- ============ 1. owner creates an invite (TABLE-returning contract) =======
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);
  SELECT * INTO v_invite FROM public.create_invite(
    p_email => 'invitee@example.test',
    p_role => 'manager',
    p_member_kind => 'consultant');
  IF v_invite.p_token IS NULL THEN
    RAISE EXCEPTION 'STEP1 FAIL: create_invite returned no token';
  END IF;
  IF length(v_invite.p_token) < 32 THEN
    RAISE EXCEPTION 'STEP1 FAIL: token too short for accept_invite (% chars)', length(v_invite.p_token);
  END IF;
  IF v_invite.p_business_name IS DISTINCT FROM 'Invite Ltd' THEN
    RAISE EXCEPTION 'STEP1 FAIL: business_name was %', v_invite.p_business_name;
  END IF;
  IF v_invite.p_seat_available IS NOT TRUE THEN
    RAISE EXCEPTION 'STEP1 FAIL: no seat available, so the invite was never created';
  END IF;
  SELECT count(*) INTO v_n FROM public.invites WHERE token = v_invite.p_token AND used = false;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'STEP1 FAIL: create_invite returned a token that was not persisted';
  END IF;
  v_token := v_invite.p_token;

  -- ============ 2. the invited user accepts ================================
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_inv::text)::text, false);
  SELECT * INTO v_acc FROM public.accept_invite(v_token);
  IF v_acc.p_business_id IS DISTINCT FROM v_biz THEN
    RAISE EXCEPTION 'STEP2 FAIL: accepted into % not %', v_acc.p_business_id, v_biz;
  END IF;
  IF v_acc.p_role IS DISTINCT FROM 'manager' THEN
    RAISE EXCEPTION 'STEP2 FAIL: role was % not manager', v_acc.p_role;
  END IF;

  -- ============ 3. invited identity is correct =============================
  SELECT count(*) INTO v_n FROM public.staff
   WHERE user_id = v_inv AND business_id = v_biz
     AND email = 'invitee@example.test' AND role = 'manager'
     AND member_kind = 'consultant';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'STEP3 FAIL: staff row missing or wrong identity/role/member_kind';
  END IF;

  -- ============ 4. the accepted user can actually reach the workspace ======
  SELECT business_id INTO v_txt FROM public.get_current_staff();
  IF v_txt::UUID IS DISTINCT FROM v_biz THEN
    RAISE EXCEPTION 'STEP4 FAIL: get_current_staff resolved % not %', v_txt, v_biz;
  END IF;
  SELECT count(*) INTO v_n FROM public.businesses WHERE id = v_biz;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'STEP4 FAIL: invited user cannot read the invited business';
  END IF;

  -- ============ 5. reuse is prevented ======================================
  -- The invitee is already a member at this point, so attempting to re-accept
  -- would be refused by the DUPLICATE-MEMBERSHIP guard, not the reuse guard --
  -- a test that passes without testing reuse. To isolate reuse, the membership
  -- is removed first, simulating a departed member whose old link is retried.
  EXECUTE 'RESET ROLE';
  DELETE FROM public.channel_members WHERE staff_id IN
    (SELECT id FROM public.staff WHERE user_id = v_inv AND business_id = v_biz);
  DELETE FROM public.staff WHERE user_id = v_inv AND business_id = v_biz;

  -- assert the invite really is consumed, while still privileged: RLS hides
  -- `invites` from a plain member, so this check cannot run as `authenticated`
  SELECT count(*) INTO v_n FROM public.invites WHERE token = v_token AND used = true;
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP5 SETUP FAIL: invite not marked used'; END IF;

  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_inv::text)::text, false);

  v_ok := false;
  BEGIN
    SELECT * INTO v_acc FROM public.accept_invite(v_token);
  EXCEPTION WHEN OTHERS THEN
    v_ok := true;
    RAISE NOTICE 'STEP5 reuse refused: %', SQLERRM;
  END;
  IF NOT v_ok THEN RAISE EXCEPTION 'STEP5 FAIL: an accepted invite was reusable'; END IF;
  SELECT count(*) INTO v_n FROM public.staff WHERE user_id = v_inv AND business_id = v_biz;
  IF v_n <> 0 THEN RAISE EXCEPTION 'STEP5 FAIL: reuse created % staff row(s)', v_n; END IF;

  -- restore the membership so case 6 can test duplicate membership
  EXECUTE 'RESET ROLE';
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind)
  VALUES ('0e700000-0000-4000-8000-0000000000c1', v_biz, v_inv, 'Invitee Restored',
          'invitee@example.test', 'manager', 'consultant');
  EXECUTE 'SET LOCAL ROLE authenticated';

  -- ============ 6. duplicate membership is prevented =======================
  -- create_invite is seat-gated: once the team is full it returns a NULL token
  -- with p_seat_available=false. So these cases seed the invite row directly and
  -- then exercise accept_invite for real, asserting the token EXISTS first so a
  -- refusal cannot be an artifact of a bogus token.
  EXECUTE 'RESET ROLE';
  INSERT INTO public.invites (business_id, email, role, member_kind, token, created_by, expires_at)
  VALUES (v_biz, 'invitee@example.test', 'staff', 'staff', repeat('a', 64), v_os, now() + interval '1 day');
  EXECUTE 'SET LOCAL ROLE authenticated';
  SELECT count(*) INTO v_n FROM public.invites WHERE token = repeat('a', 64);
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP6 SETUP FAIL: invite row not created'; END IF;

  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_inv::text)::text, false);
  v_ok := false;
  BEGIN
    SELECT * INTO v_acc FROM public.accept_invite(repeat('a', 64));
  EXCEPTION WHEN OTHERS THEN
    v_ok := true;
    IF SQLERRM NOT LIKE '%Already a member%' THEN
      RAISE EXCEPTION 'STEP6 FAIL: wrong refusal - expected duplicate-membership, got: %', SQLERRM;
    END IF;
    RAISE NOTICE 'STEP6 duplicate membership refused: %', SQLERRM;
  END;
  IF NOT v_ok THEN RAISE EXCEPTION 'STEP6 FAIL: a duplicate membership was created'; END IF;
  SELECT count(*) INTO v_n FROM public.staff WHERE user_id = v_inv AND business_id = v_biz;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'STEP6 FAIL: % staff rows for the invitee, expected 1', v_n;
  END IF;

  -- ============ 7. an expired invite is refused ============================
  EXECUTE 'RESET ROLE';
  INSERT INTO public.invites (business_id, email, role, member_kind, token, created_by, expires_at)
  VALUES (v_biz, 'invitee2@example.test', 'staff', 'staff', repeat('b', 64), v_os, now() - interval '1 day');
  EXECUTE 'SET LOCAL ROLE authenticated';
  SELECT count(*) INTO v_n FROM public.invites WHERE token = repeat('b', 64);
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP7 SETUP FAIL: expired invite row not created'; END IF;

  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_inv2::text)::text, false);
  v_ok := false;
  BEGIN
    SELECT * INTO v_acc FROM public.accept_invite(repeat('b', 64));
  EXCEPTION WHEN OTHERS THEN
    v_ok := true;
    RAISE NOTICE 'STEP7 expired invite refused: %', SQLERRM;
  END;
  IF NOT v_ok THEN RAISE EXCEPTION 'STEP7 FAIL: an expired invite was accepted'; END IF;
  SELECT count(*) INTO v_n FROM public.staff WHERE user_id = v_inv2;
  IF v_n <> 0 THEN RAISE EXCEPTION 'STEP7 FAIL: an expired invite created a staff row'; END IF;

  -- ============ 7b. POSITIVE CONTROL -- the same path accepts a valid invite
  EXECUTE 'RESET ROLE';
  INSERT INTO public.invites (business_id, email, role, member_kind, token, created_by, expires_at)
  VALUES (v_biz, 'invitee2@example.test', 'team_lead', 'partner', repeat('c', 64), v_os, now() + interval '1 day');
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_inv2::text)::text, false);
  SELECT * INTO v_acc FROM public.accept_invite(repeat('c', 64));
  IF v_acc.p_business_id IS DISTINCT FROM v_biz OR v_acc.p_role IS DISTINCT FROM 'team_lead' THEN
    RAISE EXCEPTION 'STEP7b FAIL: valid invite not accepted correctly (%)', v_acc;
  END IF;
  SELECT count(*) INTO v_n FROM public.staff
   WHERE user_id = v_inv2 AND business_id = v_biz AND role = 'team_lead' AND member_kind = 'partner';
  IF v_n <> 1 THEN RAISE EXCEPTION 'STEP7b FAIL: role/member_kind not carried from the invite'; END IF;
  RAISE NOTICE 'STEP7b positive control accepted a valid invite (role + member_kind carried)';

  -- ============ 8. the invite is bound to the invited email ================
  EXECUTE 'RESET ROLE';
  INSERT INTO public.invites (business_id, email, role, member_kind, token, created_by, expires_at)
  VALUES (v_biz, 'someone-else@example.test', 'staff', 'staff', repeat('d', 64), v_os, now() + interval '1 day');
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_staff::text)::text, false);
  v_ok := false;
  BEGIN
    SELECT * INTO v_acc FROM public.accept_invite(repeat('d', 64));
  EXCEPTION WHEN OTHERS THEN
    v_ok := true;
    IF SQLERRM NOT LIKE '%Email mismatch%' THEN
      RAISE EXCEPTION 'STEP8 FAIL: wrong refusal - expected email mismatch, got: %', SQLERRM;
    END IF;
    RAISE NOTICE 'STEP8 email mismatch refused: %', SQLERRM;
  END;
  IF NOT v_ok THEN RAISE EXCEPTION 'STEP8 FAIL: an invite was accepted by the wrong email'; END IF;

  -- ============ 9. a plain staff member cannot invite ======================
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_staff::text)::text, false);
  v_ok := false;
  BEGIN
    SELECT * INTO v_invite FROM public.create_invite(p_email => 'x@example.test');
  EXCEPTION WHEN OTHERS THEN
    v_ok := true;
    RAISE NOTICE 'STEP9 staff invite refused: %', SQLERRM;
  END;
  IF NOT v_ok THEN RAISE EXCEPTION 'STEP9 FAIL: a staff member created an invite'; END IF;

  -- ============ 10. a foreign owner cannot invite into this business =======
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_out::text)::text, false);
  v_ok := false;
  BEGIN
    SELECT * INTO v_invite FROM public.create_invite(p_email => 'y@example.test', p_business_id => v_biz);
  EXCEPTION WHEN OTHERS THEN
    v_ok := true;
    RAISE NOTICE 'STEP10 foreign invite refused: %', SQLERRM;
  END;
  IF NOT v_ok THEN RAISE EXCEPTION 'STEP10 FAIL: a foreign owner invited into another business'; END IF;

  -- ============ 11. a garbage token is refused =============================
  v_ok := false;
  BEGIN
    SELECT * INTO v_acc FROM public.accept_invite(repeat('z', 40));
  EXCEPTION WHEN OTHERS THEN v_ok := true;
  END;
  IF NOT v_ok THEN RAISE EXCEPTION 'STEP11 FAIL: a garbage token was accepted'; END IF;

  -- ============ 12. an unauthenticated caller cannot accept ================
  PERFORM set_config('request.jwt.claims', '', false);
  v_ok := false;
  BEGIN
    SELECT * INTO v_acc FROM public.accept_invite(repeat('z', 40));
  EXCEPTION WHEN OTHERS THEN v_ok := true;
  END;
  IF NOT v_ok THEN RAISE EXCEPTION 'STEP12 FAIL: an unauthenticated caller reached accept_invite'; END IF;

  -- ============ 13. revocation ==============================================
  EXECUTE 'RESET ROLE';
  INSERT INTO public.invites (business_id, email, role, member_kind, token, created_by, expires_at)
  VALUES (v_biz, 'revoked@example.test', 'staff', 'staff', repeat('f', 64), v_os, now() + interval '1 day');
  SELECT id INTO v_inv_id FROM public.invites WHERE token = repeat('f', 64);
  INSERT INTO auth.users (id, email) VALUES (v_rev, 'revoked@example.test');
  EXECUTE 'SET LOCAL ROLE authenticated';

  -- a plain staff member may not revoke
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_staff::text)::text, false);
  v_ok := false;
  BEGIN
    PERFORM public.revoke_invite(v_inv_id);
  EXCEPTION WHEN OTHERS THEN v_ok := true; END;
  IF NOT v_ok THEN RAISE EXCEPTION 'STEP13 FAIL: a staff member revoked an invite'; END IF;

  -- the owner may
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner::text)::text, false);
  IF public.revoke_invite(v_inv_id) IS NOT TRUE THEN
    RAISE EXCEPTION 'STEP13 FAIL: the owner could not revoke the invite';
  END IF;

  -- the revoked token can no longer be accepted
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_rev::text)::text, false);
  v_ok := false;
  BEGIN
    SELECT * INTO v_acc FROM public.accept_invite(repeat('f', 64));
  EXCEPTION WHEN OTHERS THEN v_ok := true; END;
  IF NOT v_ok THEN RAISE EXCEPTION 'STEP13 FAIL: a revoked invite was accepted'; END IF;

  EXECUTE 'RESET ROLE';
  RAISE NOTICE 'PASS: invitation acceptance (13 cases incl. expiry, reuse, revocation, email binding, authorization)';
END
$suite$;
