-- Attendance is read-only to clients; clock state changes are canonical RPCs.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('58880000-0000-0000-0000-000000000001', 'Attendance Privacy Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id)
VALUES
 ('58880000-0000-0000-0000-000000000101', 'Attendance Privacy A', '58880000-0000-0000-0000-000000000001'),
 ('58880000-0000-0000-0000-000000000102', 'Attendance Privacy B', '58880000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email)
VALUES
 ('58880000-0000-0000-0000-000000000201', 'attendance-owner@test.invalid'),
 ('58880000-0000-0000-0000-000000000202', 'attendance-manager@test.invalid'),
 ('58880000-0000-0000-0000-000000000203', 'attendance-employee@test.invalid'),
 ('58880000-0000-0000-0000-000000000204', 'attendance-peer@test.invalid'),
 ('58880000-0000-0000-0000-000000000205', 'attendance-outsider@test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, active, is_active)
VALUES
 ('58880000-0000-0000-0000-000000000301', '58880000-0000-0000-0000-000000000101', '58880000-0000-0000-0000-000000000201', 'attendance-owner@test.invalid', 'Attendance Owner', 'Attendance Owner', 'owner', 'owner', TRUE, TRUE),
 ('58880000-0000-0000-0000-000000000302', '58880000-0000-0000-0000-000000000101', '58880000-0000-0000-0000-000000000202', 'attendance-manager@test.invalid', 'Attendance Manager', 'Attendance Manager', 'manager', 'staff', TRUE, TRUE),
 ('58880000-0000-0000-0000-000000000303', '58880000-0000-0000-0000-000000000101', '58880000-0000-0000-0000-000000000203', 'attendance-employee@test.invalid', 'Attendance Employee', 'Attendance Employee', 'staff', 'staff', TRUE, TRUE),
 ('58880000-0000-0000-0000-000000000304', '58880000-0000-0000-0000-000000000101', '58880000-0000-0000-0000-000000000204', 'attendance-peer@test.invalid', 'Attendance Peer', 'Attendance Peer', 'staff', 'staff', TRUE, TRUE),
 ('58880000-0000-0000-0000-000000000305', '58880000-0000-0000-0000-000000000102', '58880000-0000-0000-0000-000000000205', 'attendance-outsider@test.invalid', 'Attendance Outsider', 'Attendance Outsider', 'staff', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.attendance_records (
  id, business_id, staff_id, date, check_in, check_out,
  check_in_at, check_out_at, work_hours, status, verification_status
) VALUES
 ('58880000-0000-0000-0000-000000000401', '58880000-0000-0000-0000-000000000101', '58880000-0000-0000-0000-000000000303',
  CURRENT_DATE - 1, TIME '09:00', TIME '17:00', NOW() - INTERVAL '1 day 8 hours', NOW() - INTERVAL '1 day', 8, 'present', 'verified'),
 ('58880000-0000-0000-0000-000000000402', '58880000-0000-0000-0000-000000000101', '58880000-0000-0000-0000-000000000304',
  CURRENT_DATE - 2, TIME '09:00', TIME '17:00', NOW() - INTERVAL '2 days 8 hours', NOW() - INTERVAL '2 days', 8, 'present', 'verified'),
 ('58880000-0000-0000-0000-000000000403', '58880000-0000-0000-0000-000000000102', '58880000-0000-0000-0000-000000000305',
  CURRENT_DATE - 1, TIME '09:00', TIME '17:00', NOW() - INTERVAL '1 day 8 hours', NOW() - INTERVAL '1 day', 8, 'present', 'verified')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.attendance_events (
  id, business_id, staff_id, attendance_record_id, event_type,
  client_event_id, captured_at, server_received_at, verification_status, evidence
) VALUES
 ('58880000-0000-0000-0000-000000000501', '58880000-0000-0000-0000-000000000101', '58880000-0000-0000-0000-000000000303',
  '58880000-0000-0000-0000-000000000401', 'clock_in', '58880000-0000-0000-0000-000000000601', NOW(), NOW(), 'verified', '{"source":"test"}'),
 ('58880000-0000-0000-0000-000000000502', '58880000-0000-0000-0000-000000000101', '58880000-0000-0000-0000-000000000304',
  '58880000-0000-0000-0000-000000000402', 'clock_in', '58880000-0000-0000-0000-000000000602', NOW(), NOW(), 'verified', '{"source":"test"}'),
 ('58880000-0000-0000-0000-000000000503', '58880000-0000-0000-0000-000000000102', '58880000-0000-0000-0000-000000000305',
  '58880000-0000-0000-0000-000000000403', 'clock_in', '58880000-0000-0000-0000-000000000603', NOW(), NOW(), 'verified', '{"source":"test"}')
ON CONFLICT (id) DO NOTHING;

DO $cross_business_attendance_record$
BEGIN
  INSERT INTO public.attendance_records (
    id, business_id, staff_id, date, check_in_at, status
  ) VALUES (
    '58880000-0000-0000-0000-000000000404',
    '58880000-0000-0000-0000-000000000101',
    '58880000-0000-0000-0000-000000000305',
    CURRENT_DATE - 3, NOW() - INTERVAL '3 days', 'present'
  );
  RAISE EXCEPTION 'TEST FAIL: attendance record accepted another business staff member';
EXCEPTION WHEN check_violation THEN
  RAISE NOTICE 'PASS: cross-business attendance record rejected';
END
$cross_business_attendance_record$;

DO $cross_business_attendance_event$
BEGIN
  INSERT INTO public.attendance_events (
    id, business_id, staff_id, attendance_record_id, event_type,
    client_event_id, captured_at, server_received_at
  ) VALUES (
    '58880000-0000-0000-0000-000000000504',
    '58880000-0000-0000-0000-000000000101',
    '58880000-0000-0000-0000-000000000305',
    '58880000-0000-0000-0000-000000000401',
    'clock_in', '58880000-0000-0000-0000-000000000604', NOW(), NOW()
  );
  RAISE EXCEPTION 'TEST FAIL: attendance event accepted a cross-business staff/record link';
EXCEPTION WHEN check_violation THEN
  RAISE NOTICE 'PASS: cross-business attendance event rejected';
END
$cross_business_attendance_event$;

DO $cross_staff_record_event$
BEGIN
  INSERT INTO public.attendance_events (
    id, business_id, staff_id, attendance_record_id, event_type,
    client_event_id, captured_at, server_received_at
  ) VALUES (
    '58880000-0000-0000-0000-000000000505',
    '58880000-0000-0000-0000-000000000101',
    '58880000-0000-0000-0000-000000000303',
    '58880000-0000-0000-0000-000000000402',
    'clock_in', '58880000-0000-0000-0000-000000000606', NOW(), NOW()
  );
  RAISE EXCEPTION 'TEST FAIL: attendance event accepted another employee record';
EXCEPTION WHEN check_violation THEN
  RAISE NOTICE 'PASS: attendance event cannot reference another employee record';
END
$cross_staff_record_event$;

SELECT set_config('request.jwt.claims', json_build_object('sub','58880000-0000-0000-0000-000000000203','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $employee_privacy$
DECLARE v_records INTEGER; v_events INTEGER;
BEGIN
  SELECT count(*) INTO v_records FROM public.attendance_records;
  SELECT count(*) INTO v_events FROM public.attendance_events;
  IF v_records <> 1 OR v_events <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: employee attendance visibility is not own-only (records %, events %)', v_records, v_events;
  END IF;
  RAISE NOTICE 'PASS: employee sees only own attendance records and evidence events';

  BEGIN
    UPDATE public.attendance_records SET check_out_at = NOW()
    WHERE id = '58880000-0000-0000-0000-000000000401';
    RAISE EXCEPTION 'TEST FAIL: employee edited attendance directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct attendance updates denied';
  END;
  BEGIN
    INSERT INTO public.attendance_records (business_id, staff_id, date, check_in_at, status)
    VALUES ('58880000-0000-0000-0000-000000000101','58880000-0000-0000-0000-000000000303',CURRENT_DATE,NOW(),'present');
    RAISE EXCEPTION 'TEST FAIL: employee inserted attendance directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct attendance inserts denied';
  END;
  BEGIN
    DELETE FROM public.attendance_records WHERE id = '58880000-0000-0000-0000-000000000401';
    RAISE EXCEPTION 'TEST FAIL: employee deleted attendance directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct attendance deletes denied';
  END;
  BEGIN
    INSERT INTO public.attendance_events (
      business_id, staff_id, attendance_record_id, event_type, client_event_id, captured_at, server_received_at
    ) VALUES (
      '58880000-0000-0000-0000-000000000101','58880000-0000-0000-0000-000000000303',
      '58880000-0000-0000-0000-000000000401','clock_in','58880000-0000-0000-0000-000000000605',NOW(),NOW()
    );
    RAISE EXCEPTION 'TEST FAIL: employee inserted attendance evidence directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct attendance event inserts denied';
  END;
END
$employee_privacy$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','58880000-0000-0000-0000-000000000202','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $manager_visibility$
BEGIN
  IF (SELECT count(*) FROM public.attendance_records) <> 2
     OR (SELECT count(*) FROM public.attendance_events) <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: authorized manager cannot view business attendance';
  END IF;
  BEGIN
    UPDATE public.attendance_records SET status = 'late'
    WHERE id = '58880000-0000-0000-0000-000000000401';
    RAISE EXCEPTION 'TEST FAIL: manager bypassed the guarded attendance write path';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: manager direct attendance edits denied; state changes use RPCs';
  END;
END
$manager_visibility$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','58880000-0000-0000-0000-000000000205','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $tenant_isolation$
BEGIN
  IF (SELECT count(*) FROM public.attendance_records) <> 1
     OR EXISTS (SELECT 1 FROM public.attendance_records WHERE business_id = '58880000-0000-0000-0000-000000000101') THEN
    RAISE EXCEPTION 'TEST FAIL: cross-business attendance visibility detected';
  END IF;
  RAISE NOTICE 'PASS: attendance records remain tenant-scoped';
END
$tenant_isolation$;
RESET ROLE;

DO $policy_inventory$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'attendance_records'
      AND policyname IN ('Staff access own attendance', 'Admins can manage all attendance')
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: broad attendance write policy remains';
  END IF;
  RAISE NOTICE 'PASS: legacy broad attendance write policies removed';
END
$policy_inventory$;

ROLLBACK;
