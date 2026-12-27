-- ============================================================================
-- River Ways platform-administration boundary
-- ============================================================================
-- Proves that business ownership/membership is not platform authority.
-- Uses an isolated synthetic local-test actor and rolls back every fixture.
-- No production/customer data is read or modified.
--
-- psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/44_platform_admin_boundary.sql
-- ============================================================================

BEGIN;
CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.platform_assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.platform_assert_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok (denied): %', p_description;
    RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- call was NOT denied', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- A normal customer owner. Being a business owner must not grant platform access.
INSERT INTO auth.users (id, email) VALUES
  ('a4400000-0000-0000-0000-000000000001', 'customer-owner@platform-boundary.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('a4410000-0000-0000-0000-000000000001', 'Platform Boundary Test Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('a4420000-0000-0000-0000-000000000001', 'Platform Boundary Test Business',
   'a4410000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff
  (id, business_id, user_id, name, email, role, member_kind, is_active, active)
VALUES
  ('a4430000-0000-0000-0000-000000000001',
   'a4420000-0000-0000-0000-000000000001',
   'a4400000-0000-0000-0000-000000000001',
   'Boundary Test Owner', 'customer-owner@platform-boundary.test',
   'owner', 'owner', true, true)
ON CONFLICT (id) DO NOTHING;

-- Structural checks: allowlists are RLS-enabled.
SELECT tests.platform_assert_true(
  (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.platform_admins'::regclass),
  'platform_admins has RLS enabled');
SELECT tests.platform_assert_true(
  (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.riverways_admins'::regclass),
  'riverways_admins has RLS enabled');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"a4400000-0000-0000-0000-000000000001","role":"authenticated"}', true);

-- The owner is a valid tenant owner, but neither platform allowlist grants access.
SELECT tests.platform_assert_true(
  (SELECT count(*) FROM public.platform_admins) = 0,
  'customer cannot read platform-admin allowlist');
SELECT tests.platform_assert_true(
  (SELECT count(*) FROM public.riverways_admins) = 0,
  'customer cannot read River Ways admin allowlist');

SELECT tests.platform_assert_denied(
  $q$INSERT INTO public.platform_admins(email) VALUES ('customer-owner@platform-boundary.test')$q$,
  'customer cannot grant themselves platform-admin membership');
SELECT tests.platform_assert_denied(
  $q$INSERT INTO public.riverways_admins(email) VALUES ('customer-owner@platform-boundary.test')$q$,
  'customer cannot grant themselves River Ways admin membership');

SELECT tests.platform_assert_true(
  public.is_platform_admin() = false,
  'business owner role does not satisfy platform-admin allowlist');
SELECT tests.platform_assert_true(
  public.is_riverways_admin() = false,
  'business owner role does not satisfy River Ways admin allowlist');

SELECT tests.platform_assert_true(
  (public.builder_dashboard()->>'authorized')::boolean = false,
  'builder dashboard RPC denies an ordinary customer owner');
SELECT tests.platform_assert_true(
  (public.platform_ops()->>'authorized')::boolean = false,
  'platform operations RPC denies an ordinary customer owner');
SELECT tests.platform_assert_true(
  (public.riverways_admin_overview()->>'authorized')::boolean = false,
  'River Ways admin overview RPC denies an ordinary customer owner');

ROLLBACK;
