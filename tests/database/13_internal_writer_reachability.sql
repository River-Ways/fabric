-- RED TEAM REGRESSION — anon-reachable unguarded writers
--
-- These were found by scripts/check_rpc_authorization.py, which flags the
-- intersection: SECURITY DEFINER + executable by anon + writes a table + no
-- authorization expression in the body. The database is authoritative for the
-- anon half, because several migrations revoke with dynamic pg_proc sweeps
-- that no static scan can follow.
--
-- save_meeting_decisions was confirmed by exploit. With no session at all:
--
--   save_meeting_decisions(<tenant-B meeting>,
--                          '[{"text":"INJECTED: approve the payout"}]')
--
-- wrote a decision row into another tenant's meeting. It derives the business
-- from the meeting id and never checks the caller -- the same shape as
-- approve_requisition, deny_requisition and create_portal_session.
--
-- expire_recordings (retention sweep across every business) and
-- run_integrity_repairs_internal (self-healing) have no client caller anywhere
-- in the repository, so they are closed to clients entirely and left to the
-- service role.

DO $suite$
DECLARE
  v_a_business UUID := '11111111-1111-1111-1111-111111111111';
  v_b_business UUID := '22222222-2222-2222-2222-222222222222';
  v_a_org      UUID := '33333333-3333-3333-3333-333333333333';
  v_b_org      UUID := '44444444-4444-4444-4444-444444444444';
  v_a_user     UUID := 'aaaaaaaa-0000-0000-0000-00000000000a';
  v_b_user     UUID := 'bbbbbbbb-0000-0000-0000-00000000000b';
  v_a_staff    UUID := 'aaaa0000-0000-0000-0000-0000000000a1';
  v_b_staff    UUID := 'bbbb0000-0000-0000-0000-0000000000b1';
  v_meeting    UUID := '99990000-0000-0000-0000-000000000099';
  v_rows       INT;
  v_blocked    BOOLEAN;
  v_result     JSONB;
BEGIN
  -- ------------------------------------------- anon must not reach any of these
  IF has_function_privilege('anon', 'public.save_meeting_decisions(uuid,jsonb,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute save_meeting_decisions';
  END IF;
  IF has_function_privilege('anon', 'public.expire_recordings()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute expire_recordings';
  END IF;
  IF has_function_privilege('anon', 'public.run_integrity_repairs_internal()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute run_integrity_repairs_internal';
  END IF;

  -- Internal maintenance must not be reachable by an authenticated client either.
  IF has_function_privilege('authenticated', 'public.expire_recordings()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated can execute expire_recordings (internal sweep)';
  END IF;
  IF has_function_privilege('authenticated', 'public.run_integrity_repairs_internal()', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated can execute run_integrity_repairs_internal';
  END IF;

  -- The transcription pipeline runs as the service role and must keep working.
  IF NOT has_function_privilege('authenticated', 'public.save_meeting_decisions(uuid,jsonb,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost save_meeting_decisions';
  END IF;

  -- ------------------------------------------------------------------ fixtures
  DELETE FROM public.meeting_decisions WHERE meeting_id = v_meeting;
  DELETE FROM public.meetings WHERE id = v_meeting;
  DELETE FROM public.staff WHERE id IN (v_a_staff, v_b_staff);
  DELETE FROM public.businesses WHERE id IN (v_a_business, v_b_business);
  DELETE FROM auth.users WHERE id IN (v_a_user, v_b_user);
  DELETE FROM public.organizations WHERE id IN (v_a_org, v_b_org);

  INSERT INTO public.organizations (id, name) VALUES (v_a_org, 'IW Guard A'), (v_b_org, 'IW Guard B');
  INSERT INTO public.businesses (id, name, organization_id)
    VALUES (v_a_business, 'IW Tenant A', v_a_org), (v_b_business, 'IW Tenant B', v_b_org);
  INSERT INTO auth.users (id, email)
    VALUES (v_a_user, 'iw-a@test.invalid'), (v_b_user, 'iw-b@test.invalid');
  INSERT INTO public.staff (id, business_id, user_id, email, name, role, active)
    VALUES (v_a_staff, v_a_business, v_a_user, 'iw-a@test.invalid', 'A Owner', 'owner', true),
           (v_b_staff, v_b_business, v_b_user, 'iw-b@test.invalid', 'B Staff', 'staff', true);
  INSERT INTO public.meetings (id, business_id, staff_id, title, date, start_time, status)
    VALUES (v_meeting, v_b_business, v_b_staff, 'Tenant B board meeting',
            CURRENT_DATE, '10:00', 'completed');

  -- ------------------- A: an outsider must not write decisions into tenant B
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_a_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.save_meeting_decisions(v_meeting, '[{"text":"INJECTED"}]'::jsonb, NULL);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: outsider wrote decisions into another tenant''s meeting';
  END IF;

  SELECT COUNT(*) INTO v_rows FROM public.meeting_decisions WHERE meeting_id = v_meeting;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'FAIL: % decision row(s) written by an outsider', v_rows;
  END IF;

  -- ------------------- B: the server-side path must still work
  --
  -- This is the assertion that keeps the guard honest. The transcription
  -- pipeline calls this with the service role and no JWT; a guard that simply
  -- refused everything would break meeting intelligence.
  PERFORM set_config('request.jwt.claims', '', false);
  v_result := public.save_meeting_decisions(v_meeting, '[{"text":"legit decision"}]'::jsonb, NULL);
  IF v_result->>'decisions_saved' IS NULL OR (v_result->>'decisions_saved')::int <> 1 THEN
    RAISE EXCEPTION 'FAIL: server-side save did not report one decision (%)', v_result;
  END IF;
  SELECT COUNT(*) INTO v_rows FROM public.meeting_decisions WHERE meeting_id = v_meeting;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'FAIL: server-side save wrote % rows, expected 1', v_rows;
  END IF;

  -- ------------------- C: a member of the meeting's business may save
  DELETE FROM public.meeting_decisions WHERE meeting_id = v_meeting;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_user)::text, false);
  SET LOCAL ROLE authenticated;
  PERFORM public.save_meeting_decisions(v_meeting, '[{"text":"member decision"}]'::jsonb, NULL);
  RESET ROLE;
  SELECT COUNT(*) INTO v_rows FROM public.meeting_decisions WHERE meeting_id = v_meeting;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'FAIL: the tenant''s own member could not save (rows=%)', v_rows;
  END IF;

  -- ------------------------------------------------------------------ teardown
  -- The member request JWT is still present after RESET ROLE. Clear the
  -- impersonated identity before trusted fixture cleanup across both tenants.
  RESET ROLE;
  PERFORM set_config('request.jwt.claims', '', false);
  DELETE FROM public.meeting_decisions WHERE meeting_id = v_meeting;
  DELETE FROM public.meetings WHERE id = v_meeting;
  DELETE FROM public.staff WHERE id IN (v_a_staff, v_b_staff);
  DELETE FROM public.businesses WHERE id IN (v_a_business, v_b_business);
  DELETE FROM auth.users WHERE id IN (v_a_user, v_b_user);
  DELETE FROM public.organizations WHERE id IN (v_a_org, v_b_org);

  RAISE NOTICE 'INTERNAL WRITER REACHABILITY SUITE PASS';
END
$suite$;
