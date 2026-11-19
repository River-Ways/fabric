-- ===========================================================================
-- Platform administrator identity and native MFA enforcement
-- ===========================================================================
-- Proves:
--   1. Platform admin identity is bound to auth.uid() and active status.
--   2. Platform admin actions require native Supabase AAL2.
--   3. Riverways admin actions require AAL2.
--   4. A caller cannot pass another user's ID to impersonate an admin.
-- ===========================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid, p_aal text)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated', 'aal', p_aal)::text,
    false
  );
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

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('46100000-0000-0000-0000-000000000001', 'platform-admin@security.test'),
    ('46100000-0000-0000-0000-000000000002', 'inactive-admin@security.test'),
    ('46100000-0000-0000-0000-000000000003', 'ordinary-user@security.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.platform_admins (user_id, role, is_active)
  VALUES
    ('46100000-0000-0000-0000-000000000001', 'owner', TRUE),
    ('46100000-0000-0000-0000-000000000002', 'owner', FALSE)
  ON CONFLICT (user_id) DO UPDATE
    SET role = EXCLUDED.role, is_active = EXCLUDED.is_active;

  INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
  VALUES ('46100000-0000-0000-0000-000000000001', TRUE, TRUE)
  ON CONFLICT (user_id) DO UPDATE
    SET active = EXCLUDED.active, mfa_required = EXCLUDED.mfa_required;
END $fixture$;

SET LOCAL ROLE authenticated;

SELECT tests.set_user('46100000-0000-0000-0000-000000000001', 'aal1');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin_identity()',
  ARRAY['true'], 'active platform admin identity is recognized before step-up');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin()',
  ARRAY['false'], 'platform admin authorization denies AAL1 sessions');
SELECT tests.assert_results_eq(
  'SELECT public.is_riverways_admin_identity()',
  ARRAY['true'], 'active Riverways admin identity is recognized before step-up');
SELECT tests.assert_results_eq(
  'SELECT public.is_riverways_admin()',
  ARRAY['false'], 'Riverways admin authorization denies AAL1 sessions');

SELECT tests.set_user('46100000-0000-0000-0000-000000000001', 'aal2');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin()',
  ARRAY['true'], 'active platform admin receives authorization at AAL2');
SELECT tests.assert_results_eq(
  'SELECT public.is_riverways_admin()',
  ARRAY['true'], 'active Riverways admin receives authorization at AAL2');

SELECT tests.set_user('46100000-0000-0000-0000-000000000002', 'aal2');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin_identity()',
  ARRAY['false'], 'deactivated platform admin identity is rejected');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin()',
  ARRAY['false'], 'deactivated platform admin cannot access privileged operations');

SELECT tests.set_user('46100000-0000-0000-0000-000000000003', 'aal2');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin()',
  ARRAY['false'], 'ordinary user cannot become platform admin with AAL2');
SELECT tests.assert_results_eq(
  'SELECT public.is_riverways_admin(''46100000-0000-0000-0000-000000000001''::uuid)',
  ARRAY['false'], 'ordinary user cannot impersonate an admin by supplying their user ID');

RESET ROLE;
ROLLBACK;
