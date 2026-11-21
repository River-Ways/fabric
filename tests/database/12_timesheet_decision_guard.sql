-- RED TEAM REGRESSION — timesheet decision
--
-- Two defects, and the first masked the second.
--
-- 1. decide_timesheet could never succeed. Its DECLARE block shadows the
--    `timesheets` table with `ts RECORD`, and the final RETURN QUERY was
--    written with an unqualified `WHERE id = ...`, so both the table and the
--    record exposed `id` and every call raised
--    `column reference "id" is ambiguous`. That aborted the whole invocation
--    and rolled back the status updates above it, so manager timesheet
--    approval was dead and the UI reported "Could not update timesheet"
--    every time.
--
-- 2. It had no authorization check and took the approver's identity from the
--    caller (p_approver_id), while being SECURITY DEFINER and anon-callable
--    through the 998 blanket grant. Anyone could have approved any timesheet
--    in any business and attributed it to a staff member of their choosing.
--
-- Defect 1 hid defect 2: the ambiguity error meant no write ever landed, so
-- the missing check had no visible consequence. Fixing only the query would
-- have turned a broken feature into an exploitable one, which is why this
-- suite asserts BOTH that the feature works and that the boundary holds.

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
  v_b_mgr_in_a UUID := 'cccc0000-0000-0000-0000-0000000000c2';
  v_ts         UUID := 'dddd0000-0000-0000-0000-0000000000d1';
  v_status     TEXT;
  v_approved   UUID;
  v_blocked    BOOLEAN;
  v_returned   TEXT;
BEGIN
  -- ------------------------------------------------ anon must not reach this
  IF has_function_privilege('anon', 'public.decide_timesheet(uuid,text,uuid,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute decide_timesheet';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.decide_timesheet(uuid,text,uuid,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost decide_timesheet';
  END IF;

  -- ------------------------------------------------------------------ fixtures
  DELETE FROM public.timesheets WHERE id = v_ts;
  DELETE FROM public.staff WHERE id IN (v_a_staff, v_b_staff, v_b_mgr, v_b_mgr_in_a);
  DELETE FROM public.businesses WHERE id IN (v_a_business, v_b_business);
  DELETE FROM auth.users WHERE id IN (v_a_user, v_b_user, v_b_mgr_user);
  DELETE FROM public.organizations WHERE id IN (v_a_org, v_b_org);

  INSERT INTO public.organizations (id, name) VALUES (v_a_org, 'TS Guard A'), (v_b_org, 'TS Guard B');
  INSERT INTO public.businesses (id, name, organization_id)
    VALUES (v_a_business, 'TS Tenant A', v_a_org), (v_b_business, 'TS Tenant B', v_b_org);
  INSERT INTO auth.users (id, email)
    VALUES (v_a_user, 'ts-a@test.invalid'), (v_b_user, 'ts-b@test.invalid'), (v_b_mgr_user, 'ts-bm@test.invalid');
  INSERT INTO public.staff (id, business_id, user_id, email, name, role, active)
    VALUES (v_a_staff, v_a_business, v_a_user, 'ts-a@test.invalid', 'A Owner', 'owner', true),
           (v_b_staff, v_b_business, v_b_user, 'ts-b@test.invalid', 'B Staff', 'staff', true),
           -- Same manager also has a lower-privilege membership in A, inserted first.
           (v_b_mgr_in_a, v_a_business, v_b_mgr_user, 'ts-bm-a@test.invalid', 'B Manager A', 'staff', true),
           (v_b_mgr, v_b_business, v_b_mgr_user, 'ts-bm@test.invalid', 'B Manager', 'manager', true);
  INSERT INTO public.timesheets (id, business_id, staff_id, week_start, week_end, status, total_minutes)
    VALUES (v_ts, v_b_business, v_b_staff, CURRENT_DATE - 7, CURRENT_DATE, 'submitted', 2400);

  -- ------------------- A: an outsider must not decide another tenant's sheet
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_a_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.decide_timesheet(v_ts, 'approved', v_a_staff, 'stolen', v_b_business);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: outsider decided another tenant''s timesheet';
  END IF;

  SELECT status, approved_by INTO v_status, v_approved FROM public.timesheets WHERE id = v_ts;
  IF v_status <> 'submitted' OR v_approved IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: outsider mutated the timesheet (status=%, approved_by=%)', v_status, v_approved;
  END IF;

  -- ------------------- B: a manager must not attribute the decision to someone else
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_mgr_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.decide_timesheet(v_ts, 'approved', v_a_staff, 'forge', v_b_business);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: decision was attributed to a caller-supplied approver';
  END IF;
  SELECT status INTO v_status FROM public.timesheets WHERE id = v_ts;
  IF v_status <> 'submitted' THEN
    RAISE EXCEPTION 'FAIL: forged-attribution attempt mutated the timesheet (status=%)', v_status;
  END IF;

  -- ------------------- C: multi-business manager must supply the selected business
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_mgr_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.decide_timesheet(v_ts, 'approved', v_b_mgr, '', NULL);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: ambiguous multi-business timesheet decision was accepted without p_business_id';
  END IF;

  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_mgr_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.decide_timesheet(v_ts, 'approved', v_b_mgr, '', v_a_business);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: timesheet decision accepted a business id different from the target row';
  END IF;

  -- ------------------- D: the real manager must be able to decide (feature works)
  --
  -- This is the assertion that would have caught defect 1. Before the fix it
  -- raised `column reference "id" is ambiguous` and nothing was ever approved.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_mgr_user)::text, false);
  SET LOCAL ROLE authenticated;
  SELECT t.status INTO v_returned
  FROM public.decide_timesheet(v_ts, 'approved', v_b_mgr, '', v_b_business) AS t;
  RESET ROLE;

  IF v_returned IS NULL THEN
    RAISE EXCEPTION 'FAIL: decide_timesheet returned no row (the ambiguous-id defect is back)';
  END IF;

  SELECT status, approved_by INTO v_status, v_approved FROM public.timesheets WHERE id = v_ts;
  IF v_status <> 'approved' THEN
    RAISE EXCEPTION 'FAIL: legitimate approval did not persist (status=%)', v_status;
  END IF;
  IF v_approved <> v_b_mgr THEN
    RAISE EXCEPTION 'FAIL: approver recorded as % instead of the authenticated caller', v_approved;
  END IF;

  -- ------------------- D: rejection reopens the week
  UPDATE public.timesheets SET status = 'submitted', approved_by = NULL WHERE id = v_ts;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_mgr_user)::text, false);
  SET LOCAL ROLE authenticated;
  PERFORM public.decide_timesheet(v_ts, 'rejected', v_b_mgr, 'not enough detail', v_b_business);
  RESET ROLE;
  SELECT status INTO v_status FROM public.timesheets WHERE id = v_ts;
  IF v_status <> 'reopened' THEN
    RAISE EXCEPTION 'FAIL: rejection did not reopen the week (status=%)', v_status;
  END IF;

  -- ------------------- E: an invalid decision value is refused
  v_blocked := FALSE;
  BEGIN
    PERFORM public.decide_timesheet(v_ts, 'maybe', v_b_mgr, '', v_b_business);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: invalid decision value was accepted';
  END IF;

  -- ------------------- F: only submitted sheets can be decided
  UPDATE public.timesheets SET status = 'approved' WHERE id = v_ts;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_mgr_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.decide_timesheet(v_ts, 'rejected', v_b_mgr, '', v_b_business);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: a non-submitted timesheet was decided';
  END IF;

  -- ------------------------------------------------------------------ teardown
  DELETE FROM public.timesheets WHERE id = v_ts;
  DELETE FROM public.staff WHERE id IN (v_a_staff, v_b_staff, v_b_mgr, v_b_mgr_in_a);
  DELETE FROM public.businesses WHERE id IN (v_a_business, v_b_business);
  DELETE FROM auth.users WHERE id IN (v_a_user, v_b_user, v_b_mgr_user);
  DELETE FROM public.organizations WHERE id IN (v_a_org, v_b_org);

  RAISE NOTICE 'TIMESHEET DECISION GUARD SUITE PASS';
END
$suite$;
