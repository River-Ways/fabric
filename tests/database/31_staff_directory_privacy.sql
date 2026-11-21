-- ============================================
-- Staff directory field-level privacy (COL-03)
-- ============================================
-- Proves `date_of_birth` and `emergency_contact` are not readable by an ordinary
-- business member through the table, while the two legitimate use cases still
-- work: the birthday projection (month/day only) for everyone, and the full
-- personal detail for the member themselves and for owner/admin.
--
-- Negative control: restoring the table-wide `GRANT SELECT ON public.staff TO
-- authenticated` makes GROUP 1 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/31_staff_directory_privacy.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_results_eq(
  p_query text, p_expected text[], p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_actual text[];
BEGIN
  EXECUTE format('SELECT array_agg((x)::text) FROM (%s) AS q(x)', p_query)
    INTO v_actual;
  IF COALESCE(v_actual, ARRAY[]::text[]) IS DISTINCT FROM COALESCE(p_expected, ARRAY[]::text[]) THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected %, got %', p_description, p_expected, v_actual;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

-- Asserts that reading a protected column is refused outright (a column-level
-- privilege error), which is stronger than returning NULL.
CREATE OR REPLACE FUNCTION tests.assert_column_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $test$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (column denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- reading a protected column was permitted', p_description;
END $test$;

CREATE OR REPLACE FUNCTION tests.assert_update_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $test$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (update denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- unauthorized update was permitted', p_description;
END $test$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('11111111-1111-1111-1111-111111111111', 'owner-p@biz-p.test'),
    ('33333333-3333-3333-3333-333333333333', 'staff-p@biz-p.test'),
    ('22222222-2222-2222-2222-222222222222', 'owner-q@biz-q.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('ccc00000-0000-0000-0000-000000000001', 'Org P')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('cccccccc-cccc-cccc-cccc-cccccccccccc', 'Business P', 'ccc00000-0000-0000-0000-000000000001'),
    ('dddddddd-dddd-dddd-dddd-dddddddddddd', 'Business Q', 'ccc00000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active,
                            date_of_birth, emergency_contact, phone) VALUES
    ('cc000000-0000-0000-0000-000000000001', 'cccccccc-cccc-cccc-cccc-cccccccccccc', '11111111-1111-1111-1111-111111111111', 'Owner P', 'owner-p@biz-p.test', 'owner', 'owner', true, true, '1985-03-14', 'Spouse P +2348000000001', '+2348000000001'),
    ('cc000000-0000-0000-0000-000000000002', 'cccccccc-cccc-cccc-cccc-cccccccccccc', '33333333-3333-3333-3333-333333333333', 'Staff P', 'staff-p@biz-p.test', 'staff', 'staff', true, true, '1992-07-09', 'Sibling P +2348000000002', '+2348000000002'),
    ('dd000000-0000-0000-0000-000000000001', 'dddddddd-dddd-dddd-dddd-dddddddddddd', '22222222-2222-2222-2222-222222222222', 'Owner Q', 'owner-q@biz-q.test', 'owner', 'owner', true, true, '1980-01-01', 'Spouse Q +2348000000003', '+2348000000003')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;

-- TEST GROUP 1: the protected columns are not readable through the table.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_column_denied(
  'SELECT date_of_birth FROM public.staff WHERE id = ''cc000000-0000-0000-0000-000000000001''',
  'staff cannot read a colleague''s date_of_birth from the staff table');
SELECT tests.assert_column_denied(
  'SELECT emergency_contact FROM public.staff WHERE id = ''cc000000-0000-0000-0000-000000000001''',
  'staff cannot read a colleague''s emergency_contact from the staff table');
SELECT tests.assert_column_denied(
  'SELECT date_of_birth FROM public.staff WHERE id = ''cc000000-0000-0000-0000-000000000002''',
  'staff cannot read even their own date_of_birth from the table');

SELECT tests.assert_update_denied(
  'UPDATE public.staff SET business_id = ''dddddddd-dddd-dddd-dddd-dddddddddddd'' WHERE id = ''cc000000-0000-0000-0000-000000000002''',
  'a member cannot move their own staff identity into another business');
SELECT tests.assert_results_eq(
  'SELECT business_id::text FROM public.staff WHERE id = ''cc000000-0000-0000-0000-000000000002''',
  ARRAY['cccccccc-cccc-cccc-cccc-cccccccccccc'],
  'a denied self-update leaves the original business membership unchanged');

-- The approved directory columns must still work.
SELECT tests.assert_results_eq(
  'SELECT phone FROM public.staff WHERE id = ''cc000000-0000-0000-0000-000000000001''',
  ARRAY['+2348000000001'], 'staff can still read a colleague''s professional phone number');

-- TEST GROUP 2: the birthday projection works and never exposes the year.
SELECT tests.assert_results_eq(
  'SELECT birth_month::text || ''-'' || birth_day::text FROM public.staff_visible_birthdays() WHERE staff_id = ''cc000000-0000-0000-0000-000000000001''',
  ARRAY['3-14'], 'the birthday projection returns month/day for a colleague');

SELECT tests.assert_results_eq(
  'SELECT pg_get_function_result(p.oid) ILIKE ''%date_of_birth%'''
  ' FROM pg_proc p WHERE p.proname = ''staff_visible_birthdays''',
  ARRAY['false'], 'the birthday projection does not return a raw date column');

-- The projection is tenant-scoped: Business P's staff see only Business P people.
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.staff_visible_birthdays() WHERE staff_id = ''dd000000-0000-0000-0000-000000000001''',
  ARRAY['0'], 'the birthday projection is tenant-scoped');

-- TEST GROUP 3: full personal detail is self-only for ordinary staff.
SELECT tests.assert_results_eq(
  'SELECT date_of_birth::text FROM public.staff_hr_sensitive(''cc000000-0000-0000-0000-000000000002'')',
  ARRAY['1992-07-09'], 'a member can read their own personal detail through the RPC');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.staff_hr_sensitive(''cc000000-0000-0000-0000-000000000001'')',
  ARRAY['0'], 'staff cannot read a colleague''s personal detail through the RPC');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.staff_hr_sensitive(''dd000000-0000-0000-0000-000000000001'')',
  ARRAY['0'], 'staff cannot read another business''s personal detail through the RPC');

-- TEST GROUP 4: owner/admin retain the documented HR access.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SELECT tests.assert_results_eq(
  'SELECT date_of_birth::text || ''|'' || emergency_contact FROM public.staff_hr_sensitive(''cc000000-0000-0000-0000-000000000002'')',
  ARRAY['1992-07-09|Sibling P +2348000000002'],
  'owner can read a member''s emergency contact for authorized HR use');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.staff_hr_sensitive(''dd000000-0000-0000-0000-000000000001'')',
  ARRAY['0'], 'owner cannot read another business''s personal detail');

-- TEST GROUP 5: the anon role has no path to the protected columns.
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM information_schema.column_privileges'
  ' WHERE table_schema=''public'' AND table_name=''staff'' AND grantee=''anon'''
  '   AND privilege_type=''SELECT''',
  ARRAY['0'], 'anon holds no SELECT on any staff column');

RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);

ROLLBACK;
