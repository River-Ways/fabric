-- Finance bank-account RPC role boundary.
-- A tenant member is not automatically authorized to create a bank account or
-- seed the chart of accounts. These SECURITY DEFINER functions require owner/admin.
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
    ('c1000000-0000-0000-0000-000000000001', 'owner-finance@role.test'),
    ('c1000000-0000-0000-0000-000000000002', 'staff-finance@role.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('ccc10000-0000-0000-0000-000000000001', 'Finance Role Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('c1111111-1111-1111-1111-111111111111', 'Finance Role Business', 'ccc10000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('c1000000-0000-0000-0000-000000000001', 'c1111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'Finance Owner', 'owner-finance@role.test', 'owner', 'owner', true, true),
    ('c1000000-0000-0000-0000-000000000002', 'c1111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000002', 'Finance Staff', 'staff-finance@role.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;

SELECT tests.set_user('c1000000-0000-0000-0000-000000000002');
SELECT tests.assert_call_denied(
  'SELECT public.ensure_default_chart_of_accounts(''c1111111-1111-1111-1111-111111111111'')',
  'ordinary staff cannot create or modify chart-of-accounts entries');
SELECT tests.assert_call_denied(
  'SELECT public.create_bank_account(''c1111111-1111-1111-1111-111111111111'', ''Unauthorized account'', NULL, NULL, ''current'', 999999)',
  'ordinary staff cannot create a bank account or set an opening balance');

SELECT tests.set_user('c1000000-0000-0000-0000-000000000001');
SELECT tests.assert_call_ok(
  'SELECT public.ensure_default_chart_of_accounts(''c1111111-1111-1111-1111-111111111111'')',
  'business owner can ensure the default cash account');
SELECT tests.assert_call_ok(
  'SELECT public.create_bank_account(''c1111111-1111-1111-1111-111111111111'', ''Authorized account'', NULL, NULL, ''current'', 0)',
  'business owner can create a bank account');

ROLLBACK;
