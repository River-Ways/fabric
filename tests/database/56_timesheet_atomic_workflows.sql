-- Timesheet integrity regression: submission, approval, visibility and entry locking.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('33333333-3333-3333-3333-333333333333', 'Timesheet Atomic Test');

INSERT INTO public.businesses (id, name, organization_id, timezone)
VALUES
 ('11111111-1111-1111-1111-111111111111', 'Timesheet Business A', '33333333-3333-3333-3333-333333333333', 'Africa/Lagos'),
 ('22222222-2222-2222-2222-222222222222', 'Timesheet Business B', '33333333-3333-3333-3333-333333333333', 'America/New_York');

INSERT INTO auth.users (id, email)
VALUES
 ('aaaaaaaa-0000-0000-0000-00000000000a', 'ts-owner@test.invalid'),
 ('bbbbbbbb-0000-0000-0000-00000000000b', 'ts-employee@test.invalid'),
 ('cccccccc-0000-0000-0000-00000000000c', 'ts-manager@test.invalid'),
 ('dddddddd-0000-0000-0000-00000000000d', 'ts-other@test.invalid');

INSERT INTO public.staff (id, business_id, user_id, email, name, role, active)
VALUES
 ('aaaa0000-0000-0000-0000-0000000000a1', '11111111-1111-1111-1111-111111111111', 'aaaaaaaa-0000-0000-0000-00000000000a', 'ts-owner@test.invalid', 'Timesheet Owner', 'owner', TRUE),
 ('bbbb0000-0000-0000-0000-0000000000b1', '11111111-1111-1111-1111-111111111111', 'bbbbbbbb-0000-0000-0000-00000000000b', 'ts-employee@test.invalid', 'Timesheet Employee', 'staff', TRUE),
 ('cccc0000-0000-0000-0000-0000000000c1', '11111111-1111-1111-1111-111111111111', 'cccccccc-0000-0000-0000-00000000000c', 'ts-manager@test.invalid', 'Timesheet Manager', 'manager', TRUE),
 ('dddd0000-0000-0000-0000-0000000000d2', '11111111-1111-1111-1111-111111111111', 'dddddddd-0000-0000-0000-00000000000d', 'ts-other@test.invalid', 'Other Employee', 'staff', TRUE);

INSERT INTO public.authority_graph (
  business_id, staff_id, entity_type, authority_type, approval_limit, is_active
) VALUES
 ('11111111-1111-1111-1111-111111111111', 'aaaa0000-0000-0000-0000-0000000000a1', 'timesheet', 'approve', NULL, TRUE),
 ('11111111-1111-1111-1111-111111111111', 'cccc0000-0000-0000-0000-0000000000c1', 'timesheet', 'approve', NULL, TRUE);

-- The manager's draft week is a negative-control target for cross-staff linking.
INSERT INTO public.timesheets (id, business_id, staff_id, week_start, week_end, status)
VALUES (
  'dddd0000-0000-0000-0000-0000000000d1',
  '11111111-1111-1111-1111-111111111111',
  'cccc0000-0000-0000-0000-0000000000c1',
  date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE,
  date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 6,
  'draft'
);

-- A second employee's unsubmitted draft must not be visible to managers merely
-- because they share a business; only pending approval visibility is shared.
INSERT INTO public.timesheets (id, business_id, staff_id, week_start, week_end, status)
VALUES (
  'eeee0000-0000-0000-0000-0000000000e1',
  '11111111-1111-1111-1111-111111111111',
  'dddd0000-0000-0000-0000-0000000000d2',
  date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE,
  date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 6,
  'draft'
);

INSERT INTO public.time_entries (
  id, business_id, staff_id, description, start_time, manual_minutes,
  is_manual, billable, status
) VALUES
 (
  'ffff0000-0000-0000-0000-0000000000f1',
  '11111111-1111-1111-1111-111111111111',
  'bbbb0000-0000-0000-0000-0000000000b1',
  'Employee week one billable',
  ((date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE)::TIMESTAMP + TIME '09:00') AT TIME ZONE 'Africa/Lagos',
  60, TRUE, TRUE, 'stopped'
 ),
 (
  'ffff0000-0000-0000-0000-0000000000f2',
  '11111111-1111-1111-1111-111111111111',
  'bbbb0000-0000-0000-0000-0000000000b1',
  'Employee week one non-billable',
  (((date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 1)::TIMESTAMP) + TIME '10:00') AT TIME ZONE 'Africa/Lagos',
  30, TRUE, FALSE, 'stopped'
 ),
 (
  'ffff0000-0000-0000-0000-0000000000f3',
  '11111111-1111-1111-1111-111111111111',
  'bbbb0000-0000-0000-0000-0000000000b1',
  'Employee week two cross-link negative control',
  (((date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 7)::TIMESTAMP) + TIME '09:00') AT TIME ZONE 'Africa/Lagos',
  45, TRUE, TRUE, 'stopped'
 ),
 (
  'ffff0000-0000-0000-0000-0000000000f4',
  '11111111-1111-1111-1111-111111111111',
  'cccc0000-0000-0000-0000-0000000000c1',
  'Manager week two',
  (((date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 7)::TIMESTAMP) + TIME '10:00') AT TIME ZONE 'Africa/Lagos',
  60, TRUE, TRUE, 'stopped'
 ),
 (
  'ffff0000-0000-0000-0000-0000000000f5',
  '11111111-1111-1111-1111-111111111111',
  'bbbb0000-0000-0000-0000-0000000000b1',
  'Active timer blocks submission',
  (((date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 14)::TIMESTAMP) + TIME '09:00') AT TIME ZONE 'Africa/Lagos',
  NULL, FALSE, TRUE, 'active'
 );

SELECT set_config('request.jwt.claims', json_build_object('sub','bbbbbbbb-0000-0000-0000-00000000000b','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;

-- Employee submits their own week. The request, entry links, totals and
-- approval record must be created in one server transaction.
SELECT * FROM public.submit_timesheet_for_week(
  '11111111-1111-1111-1111-111111111111',
  date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE,
  date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 6
);

DO $employee_submit$
DECLARE v_ts public.timesheets%ROWTYPE;
BEGIN
  SELECT * INTO v_ts
  FROM public.timesheets
  WHERE staff_id = 'bbbb0000-0000-0000-0000-0000000000b1'
    AND week_start = date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE;
  IF v_ts.id IS NULL OR v_ts.status <> 'submitted' OR v_ts.approval_id IS NULL
     OR v_ts.total_minutes <> 90 OR v_ts.billable_minutes <> 60 THEN
    RAISE EXCEPTION 'TEST FAIL: timesheet submission did not atomically link entries, totals and approval';
  END IF;
  IF (SELECT count(*) FROM public.time_entries
      WHERE staff_id = 'bbbb0000-0000-0000-0000-0000000000b1'
        AND timesheet_id = v_ts.id) <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: submitted timesheet did not link all eligible entries';
  END IF;
  RAISE NOTICE 'PASS: atomic timesheet submission and totals';
END
$employee_submit$;

-- Claimants cannot read a colleague's timesheet, and direct state writes are
-- not available to authenticated clients.
DO $privacy_and_write_guard$
BEGIN
  IF (SELECT count(*) FROM public.timesheets
      WHERE id = 'dddd0000-0000-0000-0000-0000000000d1') <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: employee can read a colleague timesheet';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'timesheets'
      AND policyname IN ('timesheets_viewable_by_business', 'timesheets_manageable_by_business')
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: broad business-wide timesheet policies remain active';
  END IF;

  BEGIN
    UPDATE public.timesheets SET status = 'approved'
    WHERE staff_id = 'bbbb0000-0000-0000-0000-0000000000b1';
    RAISE EXCEPTION 'TEST FAIL: employee updated timesheet state directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct timesheet writes denied';
  END;

  BEGIN
    DELETE FROM public.timesheets
    WHERE id = 'dddd0000-0000-0000-0000-0000000000d1';
    RAISE EXCEPTION 'TEST FAIL: employee deleted a colleague timesheet directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct timesheet deletes are denied';
  END;

  BEGIN
    INSERT INTO public.timesheets (business_id, staff_id, week_start, week_end, status)
    VALUES (
      '11111111-1111-1111-1111-111111111111',
      'bbbb0000-0000-0000-0000-0000000000b1',
      date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 21,
      date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 27,
      'draft'
    );
    RAISE EXCEPTION 'TEST FAIL: employee inserted a timesheet directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct timesheet insert denied';
  END;

  BEGIN
    UPDATE public.time_entries SET description = 'tampered after submit'
    WHERE id = 'ffff0000-0000-0000-0000-0000000000f1';
    RAISE EXCEPTION 'TEST FAIL: authenticated client updated a time entry directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct time-entry updates are denied at the privilege boundary';
  END;

  BEGIN
    INSERT INTO public.time_entries (
      id, business_id, staff_id, description, start_time, manual_minutes,
      is_manual, billable, status
    ) VALUES (
      'ffff0000-0000-0000-0000-0000000000f6',
      '11111111-1111-1111-1111-111111111111',
      'bbbb0000-0000-0000-0000-0000000000b1',
      'Late entry after submission',
      ((date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE::TIMESTAMP + TIME '11:00') AT TIME ZONE 'Africa/Lagos'),
      15, TRUE, FALSE, 'stopped'
    );
    RAISE EXCEPTION 'TEST FAIL: authenticated client inserted a time entry directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct time-entry inserts are denied at the privilege boundary';
  END;

  BEGIN
    UPDATE public.time_entries
    SET timesheet_id = 'dddd0000-0000-0000-0000-0000000000d1'
    WHERE id = 'ffff0000-0000-0000-0000-0000000000f3';
    RAISE EXCEPTION 'TEST FAIL: authenticated client linked an entry directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct timesheet linking is denied; the atomic submission RPC owns linkage';
  END;
END
$privacy_and_write_guard$;

-- An employee cannot submit into a different business, use the legacy RPC to
-- submit someone else's draft, or submit a week with a running timer.
DO $submission_guards$
BEGIN
  BEGIN
    PERFORM public.submit_timesheet_for_week(
      '22222222-2222-2222-2222-222222222222',
      date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE,
      date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 6
    );
    RAISE EXCEPTION 'TEST FAIL: cross-business timesheet submission succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business timesheet submission denied';
  END;

  BEGIN
    PERFORM public.submit_timesheet(
      'dddd0000-0000-0000-0000-0000000000d1',
      'cccc0000-0000-0000-0000-0000000000c1'
    );
    RAISE EXCEPTION 'TEST FAIL: employee submitted a manager timesheet';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: legacy timesheet submitter attribution is ignored';
  END;

  BEGIN
    PERFORM public.submit_timesheet_for_week(
      '11111111-1111-1111-1111-111111111111',
      date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 14,
      date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 20
    );
    RAISE EXCEPTION 'TEST FAIL: active timer was submitted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%Stop active timers%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS: active timer blocks submission';
  END;
END
$submission_guards$;

RESET ROLE;

-- Manager can read the business queue and submit their own timesheet, but
-- cannot approve their own work.
SELECT set_config('request.jwt.claims', json_build_object('sub','cccccccc-0000-0000-0000-00000000000c','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
SELECT * FROM public.submit_timesheet_for_week(
  '11111111-1111-1111-1111-111111111111',
  date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 7,
  date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 13
);
DO $manager_self$
DECLARE v_manager_ts UUID;
BEGIN
  SELECT id INTO v_manager_ts FROM public.timesheets
  WHERE staff_id = 'cccc0000-0000-0000-0000-0000000000c1'
    AND week_start = date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 7;
  IF (SELECT count(*) FROM public.timesheets
      WHERE staff_id = 'bbbb0000-0000-0000-0000-0000000000b1'
        AND week_start = date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE) <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: manager cannot read the business timesheet queue';
  END IF;
  IF (SELECT count(*) FROM public.timesheets
      WHERE id = 'eeee0000-0000-0000-0000-0000000000e1') <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: manager can read an unrelated employee draft timesheet';
  END IF;
  BEGIN
    PERFORM public.decide_timesheet(v_manager_ts, 'approved', 'cccc0000-0000-0000-0000-0000000000c1', '');
    RAISE EXCEPTION 'TEST FAIL: manager approved their own timesheet';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: timesheet creator cannot approve their own work';
  END;
END
$manager_self$;
RESET ROLE;

-- Independent owner approval must update both the approvals engine and the
-- timesheet record, and the audit action must be present.
SELECT set_config('request.jwt.claims', json_build_object('sub','aaaaaaaa-0000-0000-0000-00000000000a','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
SELECT * FROM public.decide_timesheet(
  (SELECT id FROM public.timesheets
   WHERE staff_id = 'bbbb0000-0000-0000-0000-0000000000b1'
     AND week_start = date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE),
  'approved',
  'aaaa0000-0000-0000-0000-0000000000a1',
  'Reviewed and approved'
);
SELECT * FROM public.decide_timesheet(
  (SELECT id FROM public.timesheets
   WHERE staff_id = 'cccc0000-0000-0000-0000-0000000000c1'
     AND week_start = date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 7),
  'approved',
  'aaaa0000-0000-0000-0000-0000000000a1',
  'Independent review'
);
RESET ROLE;

DO $approval_sync$
BEGIN
  IF (SELECT status FROM public.timesheets
      WHERE staff_id = 'bbbb0000-0000-0000-0000-0000000000b1'
        AND week_start = date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE) <> 'approved' THEN
    RAISE EXCEPTION 'TEST FAIL: approval decision did not update timesheet status';
  END IF;
  IF (SELECT status FROM public.approvals
      WHERE entity_type = 'timesheet'
        AND entity_id = (SELECT id FROM public.timesheets
          WHERE staff_id = 'bbbb0000-0000-0000-0000-0000000000b1'
            AND week_start = date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE)) <> 'approved' THEN
    RAISE EXCEPTION 'TEST FAIL: approval decision did not update approval status';
  END IF;
  IF (SELECT count(*) FROM public.approval_actions
      WHERE approval_id = (SELECT approval_id FROM public.timesheets
        WHERE staff_id = 'bbbb0000-0000-0000-0000-0000000000b1'
          AND week_start = date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE)) <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: timesheet decision did not create approval audit';
  END IF;
  RAISE NOTICE 'PASS: approval engine, timesheet state and audit stay synchronized';
END
$approval_sync$;

RESET ROLE;


-- The workspace-scope base introduced a five-argument direct-update overload.
-- It must be retired so no authenticated caller can bypass the canonical
-- approval decision ledger and configured approver chain.
DO $canonical_timesheet_rpc$
DECLARE
  v_legacy_count INTEGER;
  v_canonical_count INTEGER;
  v_definition TEXT;
BEGIN
  SELECT count(*) INTO v_legacy_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'decide_timesheet'
    AND p.pronargs = 5;

  SELECT count(*) INTO v_canonical_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'decide_timesheet'
    AND p.pronargs = 4;

  SELECT pg_get_functiondef(p.oid) INTO v_definition
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'decide_timesheet'
    AND p.pronargs = 4;

  IF v_legacy_count <> 0 OR v_canonical_count <> 1
     OR position('decide_approval_request' IN COALESCE(v_definition, '')) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: timesheet decisions can bypass the canonical approval engine';
  END IF;
  RAISE NOTICE 'PASS: only the canonical approval-backed timesheet decision RPC remains';
END
$canonical_timesheet_rpc$;


-- Recompute totals when an entry is detached from a draft timesheet. The old
-- aggregate must not retain minutes after the relationship is removed.
RESET ROLE;
INSERT INTO public.timesheets (
  id, business_id, staff_id, week_start, week_end, status
) VALUES (
  'eeee0000-0000-0000-0000-0000000000e2',
  '11111111-1111-1111-1111-111111111111',
  'bbbb0000-0000-0000-0000-0000000000b1',
  date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 7,
  date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 13,
  'draft'
);
INSERT INTO public.time_entries (
  id, business_id, staff_id, description, start_time, end_time,
  manual_minutes, is_manual, billable, status
) VALUES (
  'ffff0000-0000-0000-0000-0000000000f7',
  '11111111-1111-1111-1111-111111111111',
  'bbbb0000-0000-0000-0000-0000000000b1',
  'Draft timesheet relink regression',
  (((date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 8)::TIMESTAMP) + TIME '09:00') AT TIME ZONE 'Africa/Lagos',
  (((date_trunc('week', NOW() AT TIME ZONE 'Africa/Lagos')::DATE + 8)::TIMESTAMP) + TIME '09:45') AT TIME ZONE 'Africa/Lagos',
  45, TRUE, TRUE, 'stopped'
);
UPDATE public.time_entries
SET timesheet_id = 'eeee0000-0000-0000-0000-0000000000e2'
WHERE id = 'ffff0000-0000-0000-0000-0000000000f7';
DO $new_timesheet_total$
BEGIN
  IF (SELECT total_minutes FROM public.timesheets
      WHERE id = 'eeee0000-0000-0000-0000-0000000000e2') <> 45 THEN
    RAISE EXCEPTION 'TEST FAIL: attaching an entry did not update new timesheet totals';
  END IF;
END
$new_timesheet_total$;
UPDATE public.time_entries
SET timesheet_id = NULL
WHERE id = 'ffff0000-0000-0000-0000-0000000000f7';
DO $old_timesheet_total$
BEGIN
  IF (SELECT total_minutes FROM public.timesheets
      WHERE id = 'eeee0000-0000-0000-0000-0000000000e2') <> 0
     OR (SELECT billable_minutes FROM public.timesheets
      WHERE id = 'eeee0000-0000-0000-0000-0000000000e2') <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: detaching an entry left stale old timesheet totals';
  END IF;
  RAISE NOTICE 'PASS: old and new timesheet totals stay synchronized on relink';
END
$old_timesheet_total$;

ROLLBACK;
