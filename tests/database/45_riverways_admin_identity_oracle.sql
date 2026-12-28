-- River Ways authorization function contract.
-- Preserve the single UUID signature and its auth.uid() default argument.
-- Authenticated callers must only be able to check their own identity; the
-- existing UUID signature remains compatible with RLS policy dependencies.
-- Do not add overloads: Supabase's Data API does not reliably support them.

BEGIN;

DO $$
DECLARE
  v_uuid oid;
  v_uuid_def text;
  v_uuid_config text[];
  v_uuid_defaults text;
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'is_riverways_admin';

  IF v_count <> 1 THEN
    RAISE EXCEPTION
      'Expected exactly one is_riverways_admin function (UUID signature with default); found %',
      v_count;
  END IF;

  v_uuid := to_regprocedure('public.is_riverways_admin(uuid)');
  IF v_uuid IS NULL THEN
    RAISE EXCEPTION 'is_riverways_admin(uuid) must remain for RLS policy compatibility';
  END IF;

  SELECT p.prosrc, p.proconfig, pg_get_expr(p.proargdefaults, 0)
    INTO v_uuid_def, v_uuid_config, v_uuid_defaults
    FROM pg_proc p WHERE p.oid = v_uuid;

  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_uuid) THEN
    RAISE EXCEPTION 'is_riverways_admin(uuid) must remain SECURITY DEFINER';
  END IF;

  IF v_uuid_defaults IS NULL OR position('auth.uid()' IN lower(v_uuid_defaults)) = 0 THEN
    RAISE EXCEPTION 'UUID function must preserve its auth.uid() default argument for no-argument RPC calls';
  END IF;

  IF NOT EXISTS (
       SELECT 1 FROM pg_proc p
       WHERE p.oid = v_uuid AND p.pronargs = 1 AND p.pronargdefaults = 1
     ) THEN
    RAISE EXCEPTION 'is_riverways_admin must expose one UUID argument with exactly one default';
  END IF;

  IF position('auth.uid()' IN lower(v_uuid_def)) = 0
     OR position('p_user_id' IN lower(v_uuid_def)) = 0
     OR position('p_user_id = auth.uid()' IN lower(v_uuid_def)) = 0 THEN
    RAISE EXCEPTION
      'UUID function must reject authenticated target identities different from auth.uid()';
  END IF;

  IF NOT has_function_privilege('authenticated', v_uuid, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must execute its self-scoped admin-status check';
  END IF;

  IF has_function_privilege('anon', v_uuid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute is_riverways_admin';
  END IF;

  IF v_uuid_config IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM unnest(v_uuid_config) AS c(setting)
       WHERE c.setting IN ('search_path=', 'search_path=""')
     ) THEN
    RAISE EXCEPTION 'is_riverways_admin must use an empty search_path';
  END IF;

  IF NOT EXISTS (
       SELECT 1 FROM pg_proc p
       WHERE p.oid = to_regprocedure('public.builder_dashboard()')
         AND EXISTS (SELECT 1 FROM unnest(p.proconfig) AS c(setting) WHERE c.setting IN ('search_path=', 'search_path=""'))
     ) THEN
    RAISE EXCEPTION 'builder_dashboard must use an empty search_path';
  END IF;

  IF NOT EXISTS (
       SELECT 1 FROM pg_proc p
       WHERE p.oid = to_regprocedure('public.usage_cross_business_adoption()')
         AND EXISTS (SELECT 1 FROM unnest(p.proconfig) AS c(setting) WHERE c.setting IN ('search_path=', 'search_path=""'))
     ) THEN
    RAISE EXCEPTION 'usage_cross_business_adoption must use an empty search_path';
  END IF;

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
  v_dashboard jsonb;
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

  -- A request with authenticated role but no subject must not use a supplied
  -- UUID to probe the canonical River Ways roster.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('role', 'authenticated')::text,
    true
  );
  IF public.is_riverways_admin(v_admin) IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: identity-less authenticated caller can probe an admin UUID';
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

  v_dashboard := public.builder_dashboard();
  IF (v_dashboard->>'authorized')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: River Ways administrator cannot access Builder Dashboard';
  END IF;
  IF v_dashboard->>'data_scope' IS DISTINCT FROM 'aggregate_only_no_business_pii' THEN
    RAISE EXCEPTION 'TEST FAIL: Builder Dashboard did not preserve aggregate-only data scope';
  END IF;
  IF position('business_id' IN lower(v_dashboard::text)) > 0
     OR position('business_name' IN lower(v_dashboard::text)) > 0
     OR position('owner_email' IN lower(v_dashboard::text)) > 0 THEN
    RAISE EXCEPTION 'TEST FAIL: Builder Dashboard payload contains business-level identifiers';
  END IF;

  RAISE NOTICE 'ok: default-argument and UUID membership checks are self-bound';
  RAISE NOTICE 'ok: River Ways admin reaches aggregate-only Builder Dashboard';
END;
$runtime_boundary$;

ROLLBACK;
