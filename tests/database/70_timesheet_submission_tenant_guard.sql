-- Timesheet submission must be owned by the authenticated requester.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('ad100000-0000-0000-0000-000000000001', 'timesheet-owner-a@example.test'),
  ('ad100000-0000-0000-0000-000000000002', 'timesheet-owner-b@example.test'),
  ('ad100000-0000-0000-0000-000000000003', 'timesheet-staff-a@example.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('ad200000-0000-0000-0000-000000000001', 'Timesheet org A'),
  ('ad200000-0000-0000-0000-000000000002', 'Timesheet org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('ad300000-0000-0000-0000-000000000001', 'Timesheet business A', 'ad200000-0000-0000-0000-000000000001'),
  ('ad300000-0000-0000-0000-000000000002', 'Timesheet business B', 'ad200000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, is_active, active)
VALUES
  ('ad400000-0000-0000-0000-000000000001', 'ad300000-0000-0000-0000-000000000001', 'ad100000-0000-0000-0000-000000000001', 'timesheet-owner-a@example.test', 'Owner A', 'Owner A', 'owner', 'owner', true, true),
  ('ad400000-0000-0000-0000-000000000002', 'ad300000-0000-0000-0000-000000000002', 'ad100000-0000-0000-0000-000000000002', 'timesheet-owner-b@example.test', 'Owner B', 'Owner B', 'owner', 'owner', true, true),
  ('ad400000-0000-0000-0000-000000000003', 'ad300000-0000-0000-0000-000000000001', 'ad100000-0000-0000-0000-000000000003', 'timesheet-staff-a@example.test', 'Staff A', 'Staff A', 'staff', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.timesheets (id, business_id, staff_id, week_start, week_end, status)
VALUES
  ('ad500000-0000-0000-0000-000000000001', 'ad300000-0000-0000-0000-000000000001', 'ad400000-0000-0000-0000-000000000001', DATE '2026-12-21', DATE '2026-12-27', 'draft'),
  ('ad500000-0000-0000-0000-000000000002', 'ad300000-0000-0000-0000-000000000002', 'ad400000-0000-0000-0000-000000000002', DATE '2026-12-21', DATE '2026-12-27', 'draft'),
  ('ad500000-0000-0000-0000-000000000003', 'ad300000-0000-0000-0000-000000000001', 'ad400000-0000-0000-0000-000000000003', DATE '2026-12-21', DATE '2026-12-27', 'draft')
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"ad100000-0000-0000-0000-000000000001","role":"authenticated"}', false);

-- Cross-business timesheet must be denied.
DO $cross_business$
BEGIN
  BEGIN
    PERFORM * FROM public.submit_timesheet(
      'ad500000-0000-0000-0000-000000000002',
      'ad400000-0000-0000-0000-000000000001'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business timesheet submission denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: cross-business timesheet submission allowed';
END
$cross_business$;

-- A different member in the same business cannot submit another person's sheet.
DO $wrong_owner$
BEGIN
  BEGIN
    PERFORM * FROM public.submit_timesheet(
      'ad500000-0000-0000-0000-000000000003',
      'ad400000-0000-0000-0000-000000000001'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: same-business non-owner denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: same-business non-owner submitted another member''s sheet';
END
$wrong_owner$;

-- A caller cannot forge a different submitter identity.
DO $forged_submitter$
BEGIN
  BEGIN
    PERFORM * FROM public.submit_timesheet(
      'ad500000-0000-0000-0000-000000000001',
      'ad400000-0000-0000-0000-000000000002'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: forged submitter identity denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: forged submitter identity accepted';
END
$forged_submitter$;

-- Correct owner can submit; caller identity is used for approval requester.
SELECT * FROM public.submit_timesheet(
  'ad500000-0000-0000-0000-000000000001',
  'ad400000-0000-0000-0000-000000000001'
);

RESET ROLE;
DO $privileges$
BEGIN
  IF has_function_privilege('anon', 'public.submit_timesheet(uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute submit_timesheet';
  END IF;
  IF has_function_privilege('authenticated', 'public.get_active_time_entry(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated can execute arbitrary-staff active time lookup';
  END IF;
  IF has_function_privilege('authenticated', 'public.recompute_timesheet_totals(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated can recompute arbitrary timesheet totals';
  END IF;
END
$privileges$;

DO $verify$
BEGIN
  IF (SELECT status FROM public.timesheets WHERE id='ad500000-0000-0000-0000-000000000001') <> 'submitted' THEN
    RAISE EXCEPTION 'FAIL: own timesheet did not submit';
  END IF;
  IF (SELECT status FROM public.timesheets WHERE id='ad500000-0000-0000-0000-000000000002') <> 'draft' THEN
    RAISE EXCEPTION 'FAIL: cross-business timesheet changed';
  END IF;
  IF (SELECT status FROM public.timesheets WHERE id='ad500000-0000-0000-0000-000000000003') <> 'draft' THEN
    RAISE EXCEPTION 'FAIL: another member''s timesheet changed';
  END IF;
  IF (SELECT requester_id FROM public.approvals WHERE id=(SELECT approval_id FROM public.timesheets WHERE id='ad500000-0000-0000-0000-000000000001')) <> 'ad400000-0000-0000-0000-000000000001' THEN
    RAISE EXCEPTION 'FAIL: approval requester does not match authenticated staff';
  END IF;
  RAISE NOTICE 'PASS: timesheet submission authorization and persisted state';
END
$verify$;

ROLLBACK;
