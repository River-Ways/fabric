-- ===========================================================================
-- Platform administrator role separation
-- ===========================================================================
-- Active analysts may read approved operational dashboards at AAL2, but may
-- not manage platform admins, incidents, thresholds, or on-call contacts.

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

CREATE OR REPLACE FUNCTION tests.assert_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement was permitted', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('48100000-0000-0000-0000-000000000001', 'platform-owner@roles.test'),
    ('48100000-0000-0000-0000-000000000002', 'platform-analyst@roles.test'),
    ('48100000-0000-0000-0000-000000000003', 'ordinary-user@roles.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.platform_admins (user_id, role, is_active)
  VALUES
    ('48100000-0000-0000-0000-000000000001', 'owner', TRUE),
    ('48100000-0000-0000-0000-000000000002', 'analyst', TRUE)
  ON CONFLICT (user_id) DO UPDATE
    SET role = EXCLUDED.role, is_active = EXCLUDED.is_active;
END $fixture$;

SET LOCAL ROLE authenticated;

SELECT tests.set_user('48100000-0000-0000-0000-000000000001', 'aal2');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin_operator()',
  ARRAY['true'], 'platform owner can perform privileged operations at AAL2');

SELECT tests.set_user('48100000-0000-0000-0000-000000000002', 'aal2');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin_identity()',
  ARRAY['true'], 'active analyst identity is recognized');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin()',
  ARRAY['true'], 'active analyst can read approved dashboards at AAL2');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin_operator()',
  ARRAY['false'], 'analyst does not receive platform write authority');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.platform_admins',
  ARRAY['0'], 'analyst cannot read the privileged administrator allowlist');
SELECT tests.assert_results_eq(
  'SELECT (public.list_platform_thresholds() ->> ''authorized'')::boolean',
  ARRAY['true'], 'analyst can read operational thresholds');
SELECT tests.assert_denied(
  $q$SELECT public.update_platform_threshold('security.test', NULL, NULL, NULL)$q$,
  'analyst cannot change platform alert thresholds');

SELECT tests.set_user('48100000-0000-0000-0000-000000000003', 'aal2');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin()',
  ARRAY['false'], 'ordinary user cannot access platform admin dashboards');
SELECT tests.assert_results_eq(
  'SELECT public.is_platform_admin_operator()',
  ARRAY['false'], 'ordinary user cannot perform platform admin writes');

RESET ROLE;
ROLLBACK;
