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

  IF has_function_privilege('anon', 'public.platform_ops()', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not be able to invoke platform_ops()';
  END IF;

  -- service_role must NOT hold EXECUTE. Two independent reasons, both verified:
  --   1. It is a fail-closed boundary. platform_ops()/riverways_platform_analytics()
  --      authorize through is_platform_admin()/is_riverways_admin(), which resolve
  --      auth.uid() from the JWT. A service_role caller carries no JWT, so the guard
  --      can only ever return its "unauthorized" branch — granting EXECUTE would
  --      widen the reachable surface for zero legitimate capability.
  --   2. Nothing calls these functions as service_role. The only callers are
  --      src/lib/businessOS.ts and src/lib/riverwaysActivity.ts via supabase.rpc(),
  --      which run as `authenticated`. No migration has ever granted service_role
  --      EXECUTE on either function.
  -- The previous assertion demanded the opposite and therefore failed against a
  -- correct database. Do not "fix" this by granting service_role.
  IF has_function_privilege('service_role', 'public.platform_ops()', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must not hold EXECUTE on platform_ops(); it carries no JWT so the is_platform_admin() guard can never authorize it';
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

  -- Same reasoning as platform_ops() above: service_role holds no JWT, so
  -- is_riverways_admin() can never authorize it, and no caller uses that role.
  IF has_function_privilege('service_role', 'public.riverways_platform_analytics()', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must not hold EXECUTE on riverways_platform_analytics(); it carries no JWT so the is_riverways_admin() guard can never authorize it';
  END IF;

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

-- Behavioral proof, not just privilege inspection: an authenticated NON-admin
-- must receive a safe denial rather than an error or data. This is the property
-- that makes the fail-closed boundary real.
DO $$
DECLARE
  v_result jsonb;
  v_raised boolean := false;
BEGIN
  PERFORM set_config('request.jwt.claims',
                     json_build_object('sub', gen_random_uuid()::text)::text, true);
  SET LOCAL ROLE authenticated;
  BEGIN
    v_result := public.platform_ops();
  EXCEPTION WHEN others THEN
    v_raised := true;
  END;
  RESET ROLE;

  IF v_raised THEN
    RAISE EXCEPTION 'platform_ops() raised for an authenticated non-admin; it must return a safe denial instead';
  END IF;
  IF v_result IS NULL OR (v_result->>'authorized')::boolean IS NOT FALSE THEN
    RAISE EXCEPTION 'platform_ops() must report authorized=false for a non-admin, got %', v_result;
  END IF;
END
$$;

ROLLBACK;

