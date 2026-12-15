-- Attendance RPCs must resolve the explicitly selected business and never
-- fall back to an arbitrary first staff membership for multi-business users.

BEGIN;

DO $fixture$
DECLARE
  t record;
BEGIN
  FOR t IN
    SELECT tgname FROM pg_trigger
    WHERE tgrelid = 'public.businesses'::regclass
      AND NOT tgisinternal
      AND tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', t.tgname);
  END LOOP;

  INSERT INTO public.organizations (id, name)
  VALUES ('ea000000-0000-7000-8000-000000000001', 'Attendance Scope Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('ea000000-0000-7000-8000-000000000002', 'Attendance Scope A', 'ea000000-0000-7000-8000-000000000001'),
    ('ea000000-0000-7000-8000-000000000003', 'Attendance Scope B', 'ea000000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('ea000000-0000-7000-8000-000000000004', 'attendance-multi@probe.test'),
    ('ea000000-0000-7000-8000-000000000005', 'attendance-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    ('ea000000-0000-7000-8000-000000000006', 'ea000000-0000-7000-8000-000000000002',
     'ea000000-0000-7000-8000-000000000004', 'Attendance A', 'Attendance A', 'attendance.a@probe.test', 'staff', 'staff', true, true),
    ('ea000000-0000-7000-8000-000000000007', 'ea000000-0000-7000-8000-000000000003',
     'ea000000-0000-7000-8000-000000000004', 'Attendance B', 'Attendance B', 'attendance.b@probe.test', 'staff', 'staff', true, true),
    ('ea000000-0000-7000-8000-000000000008', 'ea000000-0000-7000-8000-000000000002',
     'ea000000-0000-7000-8000-000000000005', 'Foreign A', 'Foreign A', 'attendance.foreign@probe.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  FOR t IN
    SELECT tgname FROM pg_trigger
    WHERE tgrelid = 'public.businesses'::regclass
      AND NOT tgisinternal
      AND tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', t.tgname);
  END LOOP;
END
$fixture$;

DO $contract$
BEGIN
  IF to_regprocedure('public.clock_in_staff(numeric,numeric,numeric,text,text,uuid,uuid)') IS NULL
     OR to_regprocedure('public.clock_out_staff(numeric,numeric,numeric,text,text,uuid,uuid)') IS NULL
     OR to_regprocedure('public.resolve_stale_attendance_session(uuid,uuid)') IS NULL
     OR to_regprocedure('public.supersede_abandoned_attendance_sessions(uuid,uuid,uuid)') IS NULL
     OR to_regprocedure('public.supersede_abandoned_attendance_sessions(uuid,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: explicit-business attendance RPC signatures are missing';
  END IF;
  IF to_regprocedure('public.clock_in_staff(numeric,numeric,numeric,text,text,uuid)') IS NOT NULL
     OR to_regprocedure('public.clock_out_staff(numeric,numeric,numeric,text,text,uuid)') IS NOT NULL
     OR to_regprocedure('public.resolve_stale_attendance_session(uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: unscoped attendance RPC overloads remain callable';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.clock_in_staff(numeric,numeric,numeric,text,text,uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.clock_in_staff(numeric,numeric,numeric,text,text,uuid,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.clock_out_staff(numeric,numeric,numeric,text,text,uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.clock_out_staff(numeric,numeric,numeric,text,text,uuid,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.resolve_stale_attendance_session(uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.resolve_stale_attendance_session(uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.supersede_abandoned_attendance_sessions(uuid,uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.supersede_abandoned_attendance_sessions(uuid,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: attendance RPC grants are not authenticated-only';
  END IF;
END
$contract$;

DO $journey$
DECLARE
  v_result jsonb;
  v_attendance_id uuid;
  v_stale_b uuid := 'ea000000-0000-7000-8000-000000000009';
  v_stale_a uuid := 'ea000000-0000-7000-8000-000000000010';
  v_stale_b_2 uuid := 'ea000000-0000-7000-8000-000000000011';
  v_stale_b_3 uuid := 'ea000000-0000-7000-8000-000000000021';
  v_stale_b_4 uuid := 'ea000000-0000-7000-8000-000000000022';
  v_closed_at timestamptz;
  v_repaired integer;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'ea000000-0000-7000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  -- A multi-business user cannot rely on an arbitrary first staff row.
  BEGIN
    PERFORM public.clock_in_staff(p_client_event_id => 'ea000000-0000-7000-8000-000000000012');
    RAISE EXCEPTION 'TEST FAIL: unscoped multi-business clock-in was accepted' USING ERRCODE='P0001';
  EXCEPTION
    WHEN SQLSTATE '22023' THEN
      RAISE NOTICE 'PASS: multi-business clock-in requires explicit business id';
  END;

  BEGIN
    PERFORM public.clock_out_staff(p_client_event_id => 'ea000000-0000-7000-8000-000000000017');
    RAISE EXCEPTION 'TEST FAIL: unscoped multi-business clock-out was accepted' USING ERRCODE='P0001';
  EXCEPTION
    WHEN SQLSTATE '22023' THEN
      RAISE NOTICE 'PASS: multi-business clock-out requires explicit business id';
  END;

  BEGIN
    PERFORM public.resolve_stale_attendance_session(p_client_event_id => 'ea000000-0000-7000-8000-000000000018');
    RAISE EXCEPTION 'TEST FAIL: unscoped multi-business stale recovery was accepted' USING ERRCODE='P0001';
  EXCEPTION
    WHEN SQLSTATE '22023' THEN
      RAISE NOTICE 'PASS: multi-business stale recovery requires explicit business id';
  END;

  -- Seed multiple abandoned sessions to prove check-in repairs all of them,
  -- not merely the newest row, before opening today's session.
  INSERT INTO public.attendance_records(
    id, staff_id, business_id, date, check_in_at, check_in, status, check_out_at
  ) VALUES
    (v_stale_b_3, 'ea000000-0000-7000-8000-000000000007', 'ea000000-0000-7000-8000-000000000003',
     current_date - 5, now() - interval '40 hours', time '06:00', 'present', NULL),
    (v_stale_b_4, 'ea000000-0000-7000-8000-000000000007', 'ea000000-0000-7000-8000-000000000003',
     current_date - 6, now() - interval '50 hours', time '05:00', 'present', NULL)
  ON CONFLICT (id) DO NOTHING;

  v_result := public.clock_in_staff(
    p_client_event_id => 'ea000000-0000-7000-8000-000000000013',
    p_business_id => 'ea000000-0000-7000-8000-000000000003'
  );
  v_attendance_id := (v_result->>'attendance_id')::uuid;
  IF EXISTS (
    SELECT 1 FROM public.attendance_records
    WHERE id IN (v_stale_b_3, v_stale_b_4) AND check_out_at IS NULL
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: check-in left a historical abandoned session open';
  END IF;

  IF v_attendance_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.attendance_records ar
    WHERE ar.id = v_attendance_id
      AND ar.staff_id = 'ea000000-0000-7000-8000-000000000007'
      AND ar.business_id = 'ea000000-0000-7000-8000-000000000003'
      AND ar.check_out_at IS NULL
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: clock-in did not write to the selected business staff row';
  END IF;

  IF (
    SELECT count(*) FROM public.attendance_records
    WHERE staff_id = 'ea000000-0000-7000-8000-000000000007'
      AND business_id = 'ea000000-0000-7000-8000-000000000003'
      AND check_in_at IS NOT NULL
      AND check_out_at IS NULL
  ) <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: check-in did not restore the single-open-session invariant';
  END IF;

  INSERT INTO public.attendance_records(
    id, staff_id, business_id, date, check_in_at, check_in, status, check_out_at
  ) VALUES
    (v_stale_b, 'ea000000-0000-7000-8000-000000000007', 'ea000000-0000-7000-8000-000000000003',
     current_date - 2, now() - interval '30 hours', time '08:00', 'present', NULL),
    (v_stale_a, 'ea000000-0000-7000-8000-000000000006', 'ea000000-0000-7000-8000-000000000002',
     current_date - 3, now() - interval '30 hours', time '08:00', 'present', NULL)
  ON CONFLICT (id) DO NOTHING;

  PERFORM public.clock_out_staff(
    p_client_event_id => 'ea000000-0000-7000-8000-000000000014',
    p_business_id => 'ea000000-0000-7000-8000-000000000003'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.attendance_records
    WHERE id = v_stale_b AND check_out_at IS NOT NULL
  ) OR NOT EXISTS (
    SELECT 1 FROM public.attendance_records
    WHERE id = v_stale_a AND check_out_at IS NULL
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: clock-out superseded a session outside the selected business';
  END IF;

  INSERT INTO public.attendance_records(
    id, staff_id, business_id, date, check_in_at, check_in, status, check_out_at
  ) VALUES (
    v_stale_b_2, 'ea000000-0000-7000-8000-000000000007', 'ea000000-0000-7000-8000-000000000003',
    current_date - 4, now() - interval '31 hours', time '07:00', 'present', NULL
  )
  ON CONFLICT (id) DO NOTHING;

  v_result := public.resolve_stale_attendance_session(
    p_client_event_id => 'ea000000-0000-7000-8000-000000000015',
    p_business_id => 'ea000000-0000-7000-8000-000000000003'
  );
  v_repaired := (v_result->>'repaired')::integer;
  SELECT check_out_at INTO v_closed_at FROM public.attendance_records WHERE id = v_stale_b_2;
  IF v_repaired <> 1 OR v_closed_at IS NULL
     OR NOT EXISTS (SELECT 1 FROM public.attendance_records WHERE id = v_stale_a AND check_out_at IS NULL) THEN
    RAISE EXCEPTION 'TEST FAIL: stale-session recovery crossed business scope or failed to repair selected business';
  END IF;
END
$journey$;

DO $negative$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'ea000000-0000-7000-8000-000000000005', 'role', 'authenticated')::text,
    false
  );
  BEGIN
    PERFORM public.clock_in_staff(
      p_client_event_id => 'ea000000-0000-7000-8000-000000000016',
      p_business_id => 'ea000000-0000-7000-8000-000000000003'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign business clock-in was accepted' USING ERRCODE='P0001';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: clock-in for a non-member business is denied';
  END;

  BEGIN
    PERFORM public.clock_out_staff(
      p_client_event_id => 'ea000000-0000-7000-8000-000000000019',
      p_business_id => 'ea000000-0000-7000-8000-000000000003'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign business clock-out was accepted' USING ERRCODE='P0001';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: clock-out for a non-member business is denied';
  END;

  BEGIN
    PERFORM public.resolve_stale_attendance_session(
      p_client_event_id => 'ea000000-0000-7000-8000-000000000020',
      p_business_id => 'ea000000-0000-7000-8000-000000000003'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign business stale recovery was accepted' USING ERRCODE='P0001';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: stale recovery for a non-member business is denied';
  END;
END
$negative$;

ROLLBACK;
