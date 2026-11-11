-- HR tenant-consistency regression.
-- A row's business_id, employee and leave type must all belong to one business.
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
    ('d1000000-0000-0000-0000-000000000001', 'owner-hr-a@tenant.test'),
    ('d1000000-0000-0000-0000-000000000002', 'owner-hr-b@tenant.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('ddd10000-0000-0000-0000-000000000001', 'HR Tenant Org A'),
    ('eee10000-0000-0000-0000-000000000001', 'HR Tenant Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('d1111111-1111-1111-1111-111111111111', 'HR Tenant Business A', 'ddd10000-0000-0000-0000-000000000001'),
    ('e1111111-1111-1111-1111-111111111111', 'HR Tenant Business B', 'eee10000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('d1000000-0000-0000-0000-000000000001', 'd1111111-1111-1111-1111-111111111111', 'd1000000-0000-0000-0000-000000000001', 'HR Owner A', 'owner-hr-a@tenant.test', 'owner', 'owner', true, true),
    ('e1000000-0000-0000-0000-000000000002', 'e1111111-1111-1111-1111-111111111111', 'd1000000-0000-0000-0000-000000000002', 'HR Owner B', 'owner-hr-b@tenant.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leave_types (id, business_id, name, code) VALUES
    ('d2000000-0000-0000-0000-000000000001', 'd1111111-1111-1111-1111-111111111111', 'Annual A', 'ANNUAL_A'),
    ('e2000000-0000-0000-0000-000000000002', 'e1111111-1111-1111-1111-111111111111', 'Annual B', 'ANNUAL_B')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('d1000000-0000-0000-0000-000000000001');

SELECT tests.assert_call_ok(
  'INSERT INTO public.attendance_records (business_id, staff_id, date) VALUES (''d1111111-1111-1111-1111-111111111111'', ''d1000000-0000-0000-0000-000000000001'', current_date)',
  'a business owner can create attendance for an employee in the same business');

SELECT tests.assert_call_denied(
  'INSERT INTO public.attendance_records (business_id, staff_id, date) VALUES (''d1111111-1111-1111-1111-111111111111'', ''e1000000-0000-0000-0000-000000000002'', current_date)',
  'attendance cannot pair a business with another business employee');

SELECT tests.assert_call_ok(
  'INSERT INTO public.leave_requests (business_id, staff_id, leave_type_id, start_date, end_date, total_days) VALUES (''d1111111-1111-1111-1111-111111111111'', ''d1000000-0000-0000-0000-000000000001'', ''d2000000-0000-0000-0000-000000000001'', current_date + 1, current_date + 1, 1)',
  'a staff member can request leave using their own business leave type');

SELECT tests.assert_call_denied(
  'INSERT INTO public.leave_requests (business_id, staff_id, leave_type_id, start_date, end_date, total_days) VALUES (''d1111111-1111-1111-1111-111111111111'', ''d1000000-0000-0000-0000-000000000001'', ''e2000000-0000-0000-0000-000000000002'', current_date + 2, current_date + 2, 1)',
  'a leave request cannot reference another business leave type');

SELECT tests.assert_call_denied(
  'UPDATE public.leave_requests SET leave_type_id = ''e2000000-0000-0000-0000-000000000002'' WHERE staff_id = ''d1000000-0000-0000-0000-000000000001''',
  'an update cannot replace a valid leave type with another business leave type');

ROLLBACK;
