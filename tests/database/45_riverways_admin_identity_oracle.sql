-- River Ways authorization function contract.
-- Keep a zero-argument PostgREST entry point and the UUID signature used by
-- existing RLS policies. The UUID form must self-bind authenticated callers;
-- it must never become a cross-user membership oracle.
--
-- This test intentionally requires both overloads. The forward migration must
-- reconcile the clean migration chain and the live schema without dropping the
-- UUID signature or leaving PostgREST's no-argument call ambiguous.

BEGIN;

DO $$
DECLARE
  v_noarg oid;
  v_uuid oid;
  v_noarg_def text;
  v_uuid_def text;
  v_uuid_config text[];
  v_noarg_config text[];
  v_uuid_defaults text;
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'is_riverways_admin';

  IF v_count <> 2 THEN
    RAISE EXCEPTION
      'Expected exactly two is_riverways_admin entry points (no-arg API and UUID policy compatibility); found %',
      v_count;
  END IF;

  v_noarg := to_regprocedure('public.is_riverways_admin()');
  v_uuid := to_regprocedure('public.is_riverways_admin(uuid)');
  IF v_noarg IS NULL OR v_uuid IS NULL THEN
    RAISE EXCEPTION 'Both is_riverways_admin() and is_riverways_admin(uuid) must exist';
  END IF;

  SELECT p.prosrc INTO v_noarg_def FROM pg_proc p WHERE p.oid = v_noarg;
  SELECT p.prosrc, p.proconfig,
         pg_get_expr(p.proargdefaults, 0)
    INTO v_uuid_def, v_uuid_config, v_uuid_defaults
    FROM pg_proc p WHERE p.oid = v_uuid;

  SELECT p.proconfig INTO v_noarg_config
    FROM pg_proc p WHERE p.oid = v_noarg;

  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_noarg)
     OR NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_uuid) THEN
    RAISE EXCEPTION 'Both is_riverways_admin overloads must remain SECURITY DEFINER';
  END IF;

  IF position('is_riverways_admin(' IN lower(v_noarg_def)) = 0
     OR position('auth.uid()' IN lower(v_noarg_def)) = 0 THEN
    RAISE EXCEPTION 'No-argument entry point must delegate using the current auth.uid()';
  END IF;

  IF v_uuid_defaults IS NOT NULL THEN
    RAISE EXCEPTION
      'UUID overload must not have a default argument when a separate no-argument API entry point exists';
  END IF;

  IF position('auth.uid()' IN lower(v_uuid_def)) = 0
     OR position('p_user_id' IN lower(v_uuid_def)) = 0 THEN
    RAISE EXCEPTION
      'UUID overload must explicitly bind its target identity to the authenticated caller';
  END IF;

  IF NOT has_function_privilege('authenticated', v_noarg, 'EXECUTE')
     OR NOT has_function_privilege('authenticated', v_uuid, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must execute both self-scoped admin-status entry points';
  END IF;

  IF has_function_privilege('anon', v_noarg, 'EXECUTE')
     OR has_function_privilege('anon', v_uuid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute either is_riverways_admin overload';
  END IF;

  IF v_uuid_config IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM unnest(v_uuid_config) AS c(setting)
       WHERE c.setting = 'search_path='
          OR (c.setting LIKE 'search_path=%' AND c.setting LIKE '%pg_temp')
     ) THEN
    RAISE EXCEPTION 'UUID is_riverways_admin must use an empty search_path or place pg_temp last';
  END IF;

  IF v_noarg_config IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM unnest(v_noarg_config) AS c(setting)
       WHERE c.setting = 'search_path='
          OR (c.setting LIKE 'search_path=%' AND c.setting LIKE '%pg_temp')
     ) THEN
    RAISE EXCEPTION 'No-argument is_riverways_admin must use an empty search_path or place pg_temp last';
  END IF;

  -- Builder Dashboard is part of the River Ways control plane, not the
  -- separate legacy platform_admins allowlist.
  IF position(
       'is_riverways_admin()' IN lower(pg_get_functiondef(
         to_regprocedure('public.builder_dashboard()')
       ))
     ) = 0 THEN
    RAISE EXCEPTION 'builder_dashboard must authorize through is_riverways_admin()';
  END IF;

  IF to_regprocedure('public.usage_cross_business_adoption()') IS NULL THEN
    RAISE EXCEPTION 'builder_dashboard dependency usage_cross_business_adoption() is missing';
  END IF;

  IF has_function_privilege('authenticated', 'public.usage_cross_business_adoption()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.usage_cross_business_adoption()', 'EXECUTE') THEN
    RAISE EXCEPTION 'cross-business usage aggregate must remain unavailable to browser roles';
  END IF;

  IF NOT has_function_privilege('service_role', 'public.usage_cross_business_adoption()', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must retain access to the protected cross-business aggregate';
  END IF;
END;
$$;

-- Behavioural regression: a signed-in non-admin must not probe the status of
-- a different River Ways administrator. Synthetic fixtures are rolled back.
DO $fixture_setup$
BEGIN
  IF to_regclass('platform.riverways_admins') IS NULL THEN
    RAISE EXCEPTION 'platform.riverways_admins is required for the live identity contract';
  END IF;
END;
$fixture_setup$;

INSERT INTO auth.users (id, email) VALUES
  ('a4500000-0000-0000-0000-000000000001', 'synthetic-riverways-admin@identity-boundary.test'),
  ('a4500000-0000-0000-0000-000000000002', 'synthetic-customer@identity-boundary.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
VALUES ('a4500000-0000-0000-0000-000000000001', true, false)
ON CONFLICT (user_id) DO UPDATE SET active = true;

SET LOCAL ROLE authenticated;

DO $runtime_boundary$
DECLARE
  v_admin uuid := 'a4500000-0000-0000-0000-000000000001';
  v_customer uuid := 'a4500000-0000-0000-0000-000000000002';
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_customer, 'role', 'authenticated')::text,
    true
  );

  IF public.is_riverways_admin() IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary customer unexpectedly has River Ways admin access';
  END IF;
  IF public.is_riverways_admin(v_admin) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary customer can probe a different admin UUID';
  END IF;
  IF public.is_riverways_admin(v_customer) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary customer can self-assert River Ways admin status';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text,
    true
  );

  IF public.is_riverways_admin() IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: authorized River Ways administrator cannot verify own membership';
  END IF;
  IF public.is_riverways_admin(v_admin) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: UUID self-check rejected the authorized administrator';
  END IF;
  IF public.is_riverways_admin(v_customer) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: administrator can query a different user UUID';
  END IF;

  IF (public.builder_dashboard()->>'authorized')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: River Ways administrator cannot access Builder Dashboard';
  END IF;
  IF public.builder_dashboard()->>'data_scope' IS DISTINCT FROM 'aggregate_only_no_business_pii' THEN
    RAISE EXCEPTION 'TEST FAIL: Builder Dashboard did not preserve aggregate-only data scope';
  END IF;

  RAISE NOTICE 'ok: no-argument and UUID membership checks are self-bound';
  RAISE NOTICE 'ok: River Ways admin reaches aggregate-only Builder Dashboard';
END;
$runtime_boundary$;

ROLLBACK;
