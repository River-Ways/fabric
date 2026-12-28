-- River Ways authorization function contract.
-- The client-callable gate must be self-scoped: callers may only ask whether
-- the current authenticated actor is a River Ways administrator. A UUID
-- parameter would let any authenticated user probe another user's admin
-- membership. If a UUID overload is retained for internal compatibility, its
-- authenticated path must bind the requested UUID to auth.uid().
--
-- This is a schema contract test. It does not read or mutate customer rows.

BEGIN;

DO $$
DECLARE
  v_oid oid;
  v_count integer;
  v_args text;
  v_config text[];
  v_definition text;
BEGIN
  SELECT count(*)
    INTO v_count
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname = 'is_riverways_admin';

  IF v_count <> 1 THEN
    RAISE EXCEPTION
      'Expected exactly one public.is_riverways_admin overload; found %',
      v_count;
  END IF;

  SELECT p.oid,
         pg_get_function_identity_arguments(p.oid),
         p.proconfig,
         pg_get_functiondef(p.oid)
    INTO v_oid, v_args, v_config, v_definition
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname = 'is_riverways_admin';

  IF coalesce(v_args, '') NOT IN ('', 'p_user_id uuid') THEN
    RAISE EXCEPTION
      'Unexpected is_riverways_admin identity arguments: %',
      v_args;
  END IF;

  IF v_args = 'p_user_id uuid'
     AND (
       position('auth.uid() is null' IN lower(v_definition)) = 0
       OR position('p_user_id = auth.uid()' IN lower(v_definition)) = 0
     ) THEN
    RAISE EXCEPTION
      'UUID overload must allow non-authenticated service-role context only and bind authenticated requests to auth.uid()';
  END IF;

  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid = v_oid) THEN
    RAISE EXCEPTION 'is_riverways_admin must remain SECURITY DEFINER';
  END IF;

  -- The Builder Dashboard is part of the River Ways operator control plane.
  -- It must use the canonical River Ways roster, not a separate legacy
  -- platform_admins allowlist.
  IF position(
       'is_riverways_admin()' IN lower(pg_get_functiondef(
         to_regprocedure('public.builder_dashboard()')
       ))
     ) = 0 THEN
    RAISE EXCEPTION
      'builder_dashboard must authorize through the canonical is_riverways_admin() gate';
  END IF;

  IF to_regprocedure('public.usage_cross_business_adoption()') IS NULL THEN
    RAISE EXCEPTION
      'builder_dashboard dependency usage_cross_business_adoption() is missing';
  END IF;

  IF has_function_privilege('authenticated', 'public.usage_cross_business_adoption()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.usage_cross_business_adoption()', 'EXECUTE') THEN
    RAISE EXCEPTION
      'cross-business usage aggregate must remain unavailable to browser roles';
  END IF;

  IF NOT has_function_privilege('service_role', 'public.usage_cross_business_adoption()', 'EXECUTE') THEN
    RAISE EXCEPTION
      'service_role must retain access to the protected cross-business aggregate';
  END IF;

  IF NOT has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must be able to call its own admin-status gate';
  END IF;

  IF has_function_privilege('anon', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not be able to call is_riverways_admin';
  END IF;

  IF v_config IS NULL
     OR NOT EXISTS (
       SELECT 1
       FROM unnest(v_config) WITH ORDINALITY AS c(setting, ord)
       WHERE c.setting LIKE 'search_path=%'
         AND c.setting LIKE '%pg_temp'
     ) THEN
    RAISE EXCEPTION
      'is_riverways_admin must set an explicit search_path with pg_temp last';
  END IF;
END;
$$;


-- Behavioural regression: a signed-in non-admin must not probe the status
-- of a different River Ways administrator by supplying that user's UUID.
-- Both synthetic identities and the allowlist row are rolled back.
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
  -- Exercise the same role and JWT subject used by PostgREST.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_customer, 'role', 'authenticated')::text,
    true
  );

  IF public.is_riverways_admin(v_admin) IS DISTINCT FROM false THEN
    RAISE EXCEPTION
      'TEST FAIL: ordinary authenticated customer can probe a different River Ways admin UUID';
  END IF;

  IF public.is_riverways_admin(v_customer) IS DISTINCT FROM false THEN
    RAISE EXCEPTION
      'TEST FAIL: ordinary authenticated customer unexpectedly has River Ways admin access';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text,
    true
  );

  IF public.is_riverways_admin(v_admin) IS DISTINCT FROM true THEN
    RAISE EXCEPTION
      'TEST FAIL: authorized River Ways administrator cannot verify their own membership';
  END IF;

  IF public.is_riverways_admin(v_customer) IS DISTINCT FROM false THEN
    RAISE EXCEPTION
      'TEST FAIL: River Ways administrator check accepted a different user UUID';
  END IF;

  -- The canonical River Ways administrator must be able to reach the Builder
  -- Dashboard through the same server-side identity source.
  IF (public.builder_dashboard()->>'authorized')::boolean IS DISTINCT FROM true THEN
    RAISE EXCEPTION
      'TEST FAIL: River Ways administrator cannot access the Builder Dashboard';
  END IF;

  IF public.builder_dashboard()->>'data_scope' IS DISTINCT FROM 'aggregate_only_no_business_pii' THEN
    RAISE EXCEPTION
      'TEST FAIL: Builder Dashboard did not preserve aggregate-only data scope';
  END IF;

  RAISE NOTICE 'ok: authenticated River Ways membership check is self-bound';
  RAISE NOTICE 'ok: River Ways admin reaches aggregate-only Builder Dashboard';
END;
$runtime_boundary$;

ROLLBACK;
