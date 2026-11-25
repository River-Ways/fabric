-- RED TEAM REGRESSION -- time entry writers
--
-- MEASURED on PostgreSQL 17, full migration chain: neither time-entry write
-- path could insert a single row. Three NOT NULL columns were unpopulated:
--
--   start_time_tracking()     -> start_time, date, hours
--   add_manual_time_entry()   -> date, hours
--
-- start_time has been NOT NULL since 018_time_tracking.sql. date and hours were
-- added and set NOT NULL by 20261008200500_shadowed_column_repair.sql, which
-- only applied NOT NULL because it found zero NULL rows -- true only because
-- the table was empty. So the live timer could never start, manual time could
-- never be recorded, no timesheet could accumulate an entry, and
-- stop_time_tracking() returned 0 because there was nothing to stop.
--
-- This suite asserts the feature WORKS, not merely that the writers carry the
-- column names. A repair that satisfies NOT NULL while writing wrong values
-- would pass a column-name check and fail here.

DO $suite$
DECLARE
  v_org    UUID := '7a000000-0000-0000-0000-00000000000a';
  v_biz    UUID := '7b000000-0000-0000-0000-00000000000b';
  v_user   UUID := '7c000000-0000-0000-0000-00000000000c';
  v_staff  UUID := '7d000000-0000-0000-0000-00000000000d';
  v_active INTEGER;
  v_bad    INTEGER;
  v_hours  NUMERIC;
  v_min    INTEGER;
  v_start  TIMESTAMPTZ;
  v_date   DATE;
  v_blocked BOOLEAN;
BEGIN
  INSERT INTO public.organizations(id, name) VALUES (v_org, 'OrgTE')
  ON CONFLICT DO NOTHING;
  INSERT INTO public.businesses(id, name, organization_id, base_currency, entity_type)
  VALUES (v_biz, 'TEBiz', v_org, 'NGN', 'company') ON CONFLICT DO NOTHING;
  INSERT INTO auth.users(id, email) VALUES (v_user, 'te@regression.test')
  ON CONFLICT DO NOTHING;
  INSERT INTO public.staff(id, user_id, business_id, role, name, full_name, email, active)
  VALUES (v_staff, v_user, v_biz, 'staff', 'TE', 'TE', 'te@regression.test', TRUE)
  ON CONFLICT DO NOTHING;

  DELETE FROM public.time_entries WHERE staff_id = v_staff;

  -- ---------------------------------------------------- the live timer works
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user, 'role', 'authenticated')::text, TRUE);
  PERFORM public.start_time_tracking('live timer', NULL, NULL);
  RESET ROLE;

  SELECT count(*) INTO v_active
    FROM public.time_entries WHERE staff_id = v_staff AND status = 'active';
  IF v_active <> 1 THEN
    RAISE EXCEPTION 'FAIL: live timer produced % active row(s), expected 1', v_active;
  END IF;

  -- Every NOT NULL column must actually be populated.
  SELECT count(*) INTO v_bad
    FROM public.time_entries
   WHERE staff_id = v_staff
     AND (start_time IS NULL OR date IS NULL OR hours IS NULL);
  IF v_bad <> 0 THEN
    RAISE EXCEPTION 'FAIL: % row(s) left a NOT NULL column unpopulated', v_bad;
  END IF;

  -- The recorded day must match the recorded start, not today-by-accident.
  SELECT start_time, date INTO v_start, v_date
    FROM public.time_entries
   WHERE staff_id = v_staff AND status = 'active' LIMIT 1;
  IF v_date <> (v_start AT TIME ZONE 'UTC')::date THEN
    RAISE EXCEPTION 'FAIL: date (%) does not match start_time (%)', v_date, v_start;
  END IF;

  -- ------------------------------------- a second start leaves exactly one open
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user, 'role', 'authenticated')::text, TRUE);
  PERFORM public.start_time_tracking('second', NULL, NULL);
  RESET ROLE;

  SELECT count(*) INTO v_active
    FROM public.time_entries WHERE staff_id = v_staff AND status = 'active';
  IF v_active <> 1 THEN
    RAISE EXCEPTION 'FAIL: two starts left % open timers, expected 1', v_active;
  END IF;

  -- ------------------------------------------ stopping returns real minutes
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user, 'role', 'authenticated')::text, TRUE);
  SELECT public.stop_time_tracking() INTO v_min;
  RESET ROLE;
  IF v_min IS NULL THEN
    RAISE EXCEPTION 'FAIL: stop_time_tracking returned NULL';
  END IF;

  SELECT count(*) INTO v_active
    FROM public.time_entries WHERE staff_id = v_staff AND status = 'active';
  IF v_active <> 0 THEN
    RAISE EXCEPTION 'FAIL: % timer(s) still open after stop', v_active;
  END IF;

  -- ------------------------------------------------------- manual entry works
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user, 'role', 'authenticated')::text, TRUE);
  PERFORM public.add_manual_time_entry(
    'manual 90m', now() - interval '90 minutes', now(), TRUE, '{}');
  RESET ROLE;

  SELECT hours INTO v_hours
    FROM public.time_entries
   WHERE staff_id = v_staff AND description = 'manual 90m' LIMIT 1;
  IF v_hours IS NULL THEN
    RAISE EXCEPTION 'FAIL: manual entry wrote no hours';
  END IF;
  -- 90 minutes = 1.50 hours. A placeholder 0 would satisfy NOT NULL and fail here.
  IF round(v_hours, 2) <> 1.50 THEN
    RAISE EXCEPTION 'FAIL: manual hours = %, expected 1.50', v_hours;
  END IF;

  -- ------------------------------------------- a finished 'active' row is legal
  -- The running-timer invariant is `status='active' AND end_time IS NULL`, not
  -- merely `status='active'`. A completed entry may legitimately still carry
  -- status='active' (48_timesheet_lock_closure.sql builds exactly that to test
  -- draft-timesheet recompute). An index keyed only on status would reject it,
  -- so this case must keep working.
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user, 'role', 'authenticated')::text, TRUE);
  BEGIN
    INSERT INTO public.time_entries(
      business_id, staff_id, description, start_time, end_time,
      date, hours, billable, status)
    VALUES (v_biz, v_staff, 'finished active row',
            now() - interval '2 hours', now(), CURRENT_DATE, 2.00, TRUE, 'active');
  EXCEPTION WHEN OTHERS THEN
    RAISE EXCEPTION
      'FAIL: a finished entry carrying status=active was rejected: %', SQLERRM;
  END;
  RESET ROLE;

  -- And a genuine second RUNNING timer must still be refused by the index.
  v_blocked := FALSE;
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user, 'role', 'authenticated')::text, TRUE);
  PERFORM public.start_time_tracking('running one', NULL, NULL);
  RESET ROLE;
  BEGIN
    INSERT INTO public.time_entries(
      business_id, staff_id, description, start_time, date, hours, status)
    VALUES (v_biz, v_staff, 'second running', now(), CURRENT_DATE, 0, 'active');
    v_blocked := FALSE;
  EXCEPTION WHEN unique_violation THEN
    v_blocked := TRUE;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: two RUNNING timers were allowed for one staff member';
  END IF;

  -- ------------------------------------------------- anon must not reach either
  v_blocked := FALSE;
  SET ROLE anon;
  PERFORM set_config('request.jwt.claims',
    json_build_object('role', 'anon')::text, TRUE);
  BEGIN
    PERFORM public.start_time_tracking('anon', NULL, NULL);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: anon started a timer';
  END IF;

  -- ---------------------------------------------------------------- teardown
  DELETE FROM public.time_entries WHERE staff_id = v_staff;
  DELETE FROM public.staff WHERE id = v_staff;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM auth.users WHERE id = v_user;
  DELETE FROM public.organizations WHERE id = v_org;

  RAISE NOTICE 'TIME ENTRY WRITER REPAIR SUITE PASS';
END
$suite$;
