-- Time tracking, leave and timesheet tenant/role regression.
BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_call_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- call was NOT denied', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_call_ok(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE p_stmt;
  RAISE NOTICE 'ok (allowed): %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('d3000000-0000-0000-0000-000000000001', 'time-staff-a@tenant.test'),
    ('d3000000-0000-0000-0000-000000000002', 'time-owner-b@tenant.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('d3300000-0000-0000-0000-000000000001', 'Time Tenant Org A'),
    ('e3300000-0000-0000-0000-000000000001', 'Time Tenant Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('d3111111-1111-1111-1111-111111111111', 'Time Tenant Business A', 'd3300000-0000-0000-0000-000000000001'),
    ('e3111111-1111-1111-1111-111111111111', 'Time Tenant Business B', 'e3300000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('d3000000-0000-0000-0000-000000000001', 'd3111111-1111-1111-1111-111111111111', 'd3000000-0000-0000-0000-000000000001', 'Time Staff A', 'time-staff-a@tenant.test', 'staff', 'employee', true, true),
    ('e3000000-0000-0000-0000-000000000002', 'e3111111-1111-1111-1111-111111111111', 'd3000000-0000-0000-0000-000000000002', 'Time Owner B', 'time-owner-b@tenant.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.time_off_requests (id, business_id, staff_id, leave_type, start_date, end_date, total_days, reason, status) VALUES
    ('e4000000-0000-0000-0000-000000000002', 'e3111111-1111-1111-1111-111111111111', 'e3000000-0000-0000-0000-000000000002', 'vacation', current_date + 1, current_date + 1, 1, 'Fixture', 'pending')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.timesheets (id, business_id, staff_id, week_start, week_end, status) VALUES
    ('e5000000-0000-0000-0000-000000000002', 'e3111111-1111-1111-1111-111111111111', 'e3000000-0000-0000-0000-000000000002', current_date, current_date, 'submitted')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('d3000000-0000-0000-0000-000000000001');

SELECT tests.assert_call_ok(
  'SELECT public.start_time_tracking(''Working'', NULL, NULL, ''{}''::text[], ''d3111111-1111-1111-1111-111111111111'')',
  'a staff member can start a timer in their active business');

SELECT tests.assert_call_ok(
  'SELECT public.get_active_time_entry(''d3111111-1111-1111-1111-111111111111'')',
  'a staff member can read their active timer in the same business');

SELECT tests.assert_call_ok(
  'SELECT public.stop_time_tracking(''d3111111-1111-1111-1111-111111111111'')',
  'a staff member can stop their timer in the same business');

SELECT tests.assert_call_ok(
  'SELECT public.add_manual_time_entry(''Manual entry'', now() - interval ''2 hours'', now() - interval ''1 hour'', true, ''{}''::text[], ''d3111111-1111-1111-1111-111111111111'')',
  'a staff member can add manual time in their active business');

SELECT tests.assert_call_ok(
  'SELECT public.request_time_off(''vacation'', current_date + 1, current_date + 1, ''Personal day'', ''d3111111-1111-1111-1111-111111111111'')',
  'a staff member can request time off in their active business');

SELECT tests.assert_call_denied(
  'SELECT public.start_time_tracking(''Wrong tenant'', NULL, NULL, ''{}''::text[], ''e3111111-1111-1111-1111-111111111111'')',
  'a staff member cannot start a timer in another business');

SELECT tests.assert_call_denied(
  'SELECT public.stop_time_tracking(''e3111111-1111-1111-1111-111111111111'')',
  'a staff member cannot stop another business timer');

SELECT tests.assert_call_denied(
  'SELECT public.get_active_time_entry(''e3111111-1111-1111-1111-111111111111'')',
  'a staff member cannot read another business timer');

SELECT tests.assert_call_denied(
  'SELECT public.add_manual_time_entry(''Wrong tenant'', now() - interval ''2 hours'', now() - interval ''1 hour'', true, ''{}''::text[], ''e3111111-1111-1111-1111-111111111111'')',
  'a staff member cannot add manual time in another business');

SELECT tests.assert_call_denied(
  'SELECT public.request_time_off(''vacation'', current_date + 1, current_date + 1, ''Wrong tenant'', ''e3111111-1111-1111-1111-111111111111'')',
  'a staff member cannot request leave in another business');

SELECT tests.assert_call_denied(
  'SELECT public.approve_time_off(''e4000000-0000-0000-0000-000000000002'', ''e3111111-1111-1111-1111-111111111111'')',
  'a staff member cannot approve leave in another business');

SELECT tests.assert_call_denied(
  'SELECT public.deny_time_off(''e4000000-0000-0000-0000-000000000002'', ''No'', ''e3111111-1111-1111-1111-111111111111'')',
  'a staff member cannot deny leave in another business');

SELECT tests.assert_call_denied(
  'SELECT * FROM public.submit_timesheet(''e5000000-0000-0000-0000-000000000002'', ''e3000000-0000-0000-0000-000000000002'', ''e3111111-1111-1111-1111-111111111111'')',
  'a staff member cannot submit another business timesheet');

SELECT tests.assert_call_denied(
  'SELECT * FROM public.decide_timesheet(''e5000000-0000-0000-0000-000000000002'', ''approved'', ''e3000000-0000-0000-0000-000000000002'', NULL, ''e3111111-1111-1111-1111-111111111111'')',
  'a staff member cannot decide another business timesheet');

SELECT tests.assert_call_denied(
  'INSERT INTO public.time_entries (business_id, staff_id, start_time, status) VALUES (''d3111111-1111-1111-1111-111111111111'', ''e3000000-0000-0000-0000-000000000002'', now(), ''active'')',
  'direct time-entry writes cannot pair a business with another business employee');

SELECT tests.assert_call_denied(
  'INSERT INTO public.time_off_requests (business_id, staff_id, leave_type, start_date, end_date, total_days) VALUES (''d3111111-1111-1111-1111-111111111111'', ''e3000000-0000-0000-0000-000000000002'', ''vacation'', current_date + 1, current_date + 1, 1)',
  'direct leave requests cannot pair a business with another business employee');

SELECT tests.assert_call_denied(
  'INSERT INTO public.timesheets (business_id, staff_id, week_start, week_end, status) VALUES (''d3111111-1111-1111-1111-111111111111'', ''e3000000-0000-0000-0000-000000000002'', current_date, current_date, ''draft'')',
  'direct timesheets cannot pair a business with another business employee');

SELECT tests.assert_call_denied(
  'UPDATE public.time_off_requests SET status = ''approved'' WHERE staff_id = ''d3000000-0000-0000-0000-000000000001'' AND status = ''pending''',
  'employees cannot approve their own leave requests');

SELECT tests.assert_call_denied(
  'UPDATE public.timesheets SET status = ''approved'' WHERE staff_id = ''d3000000-0000-0000-0000-000000000001'' AND status = ''draft''',
  'employees cannot approve their own draft timesheets');

SELECT tests.assert_call_ok(
  'INSERT INTO public.timesheets (id, business_id, staff_id, week_start, week_end, status) VALUES (''d5000000-0000-0000-0000-000000000001'', ''d3111111-1111-1111-1111-111111111111'', ''d3000000-0000-0000-0000-000000000001'', current_date, current_date, ''draft'')',
  'an employee can create their own draft timesheet');

SELECT tests.assert_call_ok(
  'INSERT INTO public.time_entries (business_id, staff_id, start_time, end_time, status) VALUES (''d3111111-1111-1111-1111-111111111111'', ''d3000000-0000-0000-0000-000000000001'', current_date::timestamptz, current_date::timestamptz + interval ''30 minutes'', ''stopped'')',
  'an employee can record time in their own business');

SELECT tests.assert_call_ok(
  'SELECT * FROM public.submit_timesheet(''d5000000-0000-0000-0000-000000000001'', ''d3000000-0000-0000-0000-000000000001'', ''d3111111-1111-1111-1111-111111111111'')',
  'an employee can submit their own timesheet');

SELECT tests.assert_call_denied(
  'SELECT * FROM public.decide_timesheet(''d5000000-0000-0000-0000-000000000001'', ''approved'', ''d3000000-0000-0000-0000-000000000001'', NULL, ''d3111111-1111-1111-1111-111111111111'')',
  'an ordinary employee cannot approve their own timesheet');

SELECT tests.set_user('d3000000-0000-0000-0000-000000000002');

SELECT tests.assert_call_ok(
  'SELECT public.approve_time_off(''e4000000-0000-0000-0000-000000000002'', ''e3111111-1111-1111-1111-111111111111'')',
  'a business owner can approve leave in their own business');

SELECT tests.assert_call_ok(
  'SELECT * FROM public.decide_timesheet(''e5000000-0000-0000-0000-000000000002'', ''approved'', ''e3000000-0000-0000-0000-000000000002'', NULL, ''e3111111-1111-1111-1111-111111111111'')',
  'a business owner can approve a submitted timesheet in their own business');

ROLLBACK;
