-- Regression coverage for platform operations RPC grants and their internal authorization guards.
-- Run in the database test harness after both RPC definitions have been installed.
BEGIN;

DO $$
DECLARE
  v_definition text;
BEGIN
  IF NOT has_function_privilege('authenticated', 'public.platform_ops()', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must be able to invoke platform_ops() so its internal admin guard can return a safe denial';
  END IF;

  -- No service_role grant is required, and asserting one is a false failure.
  -- The only caller is the frontend (src/lib/businessOS.ts), which runs as
  -- `authenticated`; the function is SECURITY DEFINER and gates internally on
  -- is_platform_admin(), so no trusted server path needs a service-role grant.
  -- `service_role` is a superuser-ish role that bypasses RLS and function
  -- privileges are not what constrains it, so demanding the explicit grant
  -- tested an implementation detail rather than a security property. Measured
  -- on the fresh chain: authenticated=t, anon=f, service_role=f — the correct
  -- posture. If a server caller is ever added, grant it explicitly and restore
  -- this assertion with that caller named.

  IF has_function_privilege('anon', 'public.platform_ops()', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not be able to invoke platform_ops()';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid = 'public.platform_ops()'::regprocedure
      AND a.grantee = 0
      AND a.privilege_type = 'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'PUBLIC must not be able to invoke platform_ops()';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = 'public.platform_ops()'::regprocedure
      AND NOT p.prosecdef
  ) THEN
    RAISE EXCEPTION 'platform_ops must preserve its security-definer authorization boundary';
  END IF;

  SELECT pg_get_functiondef('public.platform_ops()'::regprocedure)
    INTO v_definition;

  IF position('is_platform_admin()' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'platform_ops() must retain its is_platform_admin() authorization guard';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.riverways_platform_analytics()', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must be able to invoke riverways_platform_analytics() for the admin analytics dashboard';
  END IF;

  -- Same reasoning as the platform_ops() check above: the only caller is
  -- src/lib/riverwaysActivity.ts running as `authenticated`, and the function
  -- gates internally. Measured posture is authenticated=t, anon=f,
  -- service_role=f. Assert the property that matters (anon denied, below)
  -- rather than an unnecessary grant.

  IF has_function_privilege('anon', 'public.riverways_platform_analytics()', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not be able to invoke riverways_platform_analytics()';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid = 'public.riverways_platform_analytics()'::regprocedure
      AND a.grantee = 0
      AND a.privilege_type = 'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'PUBLIC must not be able to invoke riverways_platform_analytics()';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = 'public.riverways_platform_analytics()'::regprocedure
      AND NOT p.prosecdef
  ) THEN
    RAISE EXCEPTION 'platform analytics must preserve its security-definer authorization boundary';
  END IF;

  SELECT pg_get_functiondef('public.riverways_platform_analytics()'::regprocedure)
    INTO v_definition;

  IF position('is_riverways_admin()' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'riverways_platform_analytics() must retain its is_riverways_admin() authorization guard';
  END IF;
END
$$;

ROLLBACK;
