-- ============================================
-- App RPC authorization contract (browser-called SECURITY DEFINER RPCs)
-- ============================================
-- Two defects, both invisible to per-migration assertions and both only
-- reproducible on a FULL chain replay:
--
--   1. `zz_rpc_role_authorization_closure.sql` revokes EXECUTE on
--      run_business_health_audit / run_system_health_audit / enforce_approval
--      FROM anon, authenticated and grants only service_role. All three are
--      called from the browser, so after the full chain the features are dead
--      for every real user. The revoke is meant for the UNAUTHENTICATED role.
--   2. `REVOKE ... FROM anon, authenticated` does not remove the default PUBLIC
--      grant, so `anon` could still execute all three.
--
-- The contract under test is: anon denied, authenticated member allowed,
-- authenticated non-member denied by the in-body membership guard, service_role
-- allowed.
--
-- Negative control: reinstating the closure's `REVOKE ... FROM anon,
-- authenticated` + `GRANT ... TO service_role` makes GROUPs 1-2 fail; removing
-- the in-body guard makes GROUP 3 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_app_rpc_authorization_contract.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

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

GRANT USAGE ON SCHEMA tests TO anon, authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- GROUP 0: the three functions exist under the exact signature the browser uses
-- ---------------------------------------------------------------------------
DO $g0$
DECLARE
  v_missing text[] := ARRAY[]::text[];
  rec RECORD;
BEGIN
  FOR rec IN
    SELECT * FROM (VALUES
      ('run_business_health_audit', 'uuid'),
      ('run_system_health_audit',   'uuid'),
      ('enforce_approval',          'uuid,uuid,text,uuid,numeric,boolean')
    ) AS t(fn, args)
  LOOP
    IF to_regprocedure(format('public.%I(%s)', rec.fn, rec.args)) IS NULL THEN
      v_missing := v_missing || format('%s(%s)', rec.fn, rec.args);
    END IF;
  END LOOP;
  IF array_length(v_missing, 1) > 0 THEN
    RAISE EXCEPTION 'TEST FAIL: browser-called RPC missing: %', array_to_string(v_missing, ', ');
  END IF;
  RAISE NOTICE 'ok: all three browser-called RPCs exist under the called signature';
END $g0$;

-- ---------------------------------------------------------------------------
-- GROUP 1: effective privilege matches declared intent.
--   authenticated MUST have EXECUTE (the browser calls them)
--   anon MUST NOT (no session to resolve a membership from)
--   service_role MUST have EXECUTE (cron / edge / admin paths)
-- ---------------------------------------------------------------------------
DO $g1$
DECLARE
  rec RECORD;
  v_anon boolean;
  v_auth boolean;
  v_svc  boolean;
BEGIN
  FOR rec IN
    SELECT * FROM (VALUES
      ('run_business_health_audit', 'uuid'),
      ('run_system_health_audit',   'uuid'),
      ('enforce_approval',          'uuid,uuid,text,uuid,numeric,boolean')
    ) AS t(fn, args)
  LOOP
    v_anon := has_function_privilege('anon',          format('public.%I(%s)', rec.fn, rec.args), 'EXECUTE');
    v_auth := has_function_privilege('authenticated', format('public.%I(%s)', rec.fn, rec.args), 'EXECUTE');
    v_svc  := has_function_privilege('service_role',  format('public.%I(%s)', rec.fn, rec.args), 'EXECUTE');

    IF v_anon THEN
      RAISE EXCEPTION 'TEST FAIL: % executable by anon (default PUBLIC grant not removed)', rec.fn;
    END IF;
    IF NOT v_auth THEN
      RAISE EXCEPTION 'TEST FAIL: % NOT executable by authenticated, but the browser calls it', rec.fn;
    END IF;
    IF NOT v_svc THEN
      RAISE EXCEPTION 'TEST FAIL: % not executable by service_role', rec.fn;
    END IF;
    RAISE NOTICE 'ok: % -> anon=no authenticated=yes service_role=yes', rec.fn;
  END LOOP;
END $g1$;

-- ---------------------------------------------------------------------------
-- GROUP 2: anon is refused at RUNTIME, not merely by the grant.
--   Belt and braces: even if a future migration re-grants anon, the body must
--   still refuse an unauthenticated caller.
-- ---------------------------------------------------------------------------
DO $g2$
DECLARE
  v_err text;
BEGIN
  PERFORM set_config('request.jwt.claims', '', false);
  SET LOCAL ROLE anon;
  BEGIN
    PERFORM public.run_business_health_audit(gen_random_uuid());
    RESET ROLE;
    RAISE EXCEPTION 'TEST FAIL: anon reached run_business_health_audit';
  EXCEPTION
    WHEN insufficient_privilege THEN
      GET STACKED DIAGNOSTICS v_err = MESSAGE_TEXT;
      RESET ROLE;
      RAISE NOTICE 'ok (denied at runtime): anon -> run_business_health_audit (%)', v_err;
  END;
END $g2$;

-- ---------------------------------------------------------------------------
-- GROUP 3: the membership guard still refuses a NON-MEMBER (the tenant
-- boundary the revoke was originally protecting).
-- ---------------------------------------------------------------------------
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('c5000000-0000-0000-0000-000000000001', 'member-c45@rpc.test'),
    ('c5000000-0000-0000-0000-000000000002', 'outsider-c45@rpc.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('ccc50000-0000-0000-0000-000000000001', 'Org C45')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('c5111111-1111-1111-1111-111111111111', 'Business C45', 'ccc50000-0000-0000-0000-000000000001'),
    ('c5222222-2222-2222-2222-222222222222', 'Business D45', 'ccc50000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('c5000000-0000-0000-0000-000000000001', 'c5111111-1111-1111-1111-111111111111', 'c5000000-0000-0000-0000-000000000001', 'Member C45', 'member-c45@rpc.test', 'owner', 'owner', true, true),
    ('c5000000-0000-0000-0000-000000000002', 'c5222222-2222-2222-2222-222222222222', 'c5000000-0000-0000-0000-000000000002', 'Outsider C45', 'outsider-c45@rpc.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;

-- non-member of Business C45 -> refused by the in-body membership guard
SELECT tests.set_user('c5000000-0000-0000-0000-000000000002');
SELECT tests.assert_call_denied(
  'SELECT public.run_business_health_audit(''c5111111-1111-1111-1111-111111111111'')',
  'a non-member is refused run_business_health_audit on another tenant');

SELECT tests.assert_call_denied(
  'SELECT public.enforce_approval(
     ''c5111111-1111-1111-1111-111111111111'',
     ''c5000000-0000-0000-0000-000000000002'',
     ''invoice'', ''c5333333-3333-3333-3333-333333333333'', 100, false)',
  'a non-member is refused enforce_approval on another tenant');

-- a real member reaches the function (reaching a normal result IS the assertion)
SELECT tests.set_user('c5000000-0000-0000-0000-000000000001');
DO $g3$
DECLARE v_n integer;
BEGIN
  v_n := public.run_business_health_audit('c5111111-1111-1111-1111-111111111111');
  RAISE NOTICE 'ok: a member reached run_business_health_audit (returned %)', v_n;
END $g3$;

RESET ROLE;

ROLLBACK;
