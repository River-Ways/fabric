-- Module-gate membership closure.
--
-- The original two-flag module gate checked plan tier and readiness but did
-- not bind p_business_id to the authenticated caller. A signed-in user could
-- therefore probe another workspace's plan/module configuration by supplying
-- its UUID. This migration makes membership a prerequisite for all three
-- public module-gate RPCs. It does not replace table RLS or functional-role
-- authorization; those remain separate enforcement layers.
--
-- Idempotent: CREATE OR REPLACE preserves signatures and grants are reset
-- explicitly. The trusted service_role remains available for server jobs.

CREATE OR REPLACE FUNCTION public.resolve_plan_tier(p_business_id UUID)
RETURNS INTEGER
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth, extensions, pg_temp
AS $fn$
DECLARE
  v_plan TEXT;
BEGIN
  IF auth.role() IS DISTINCT FROM 'service_role'
     AND NOT EXISTS (
       SELECT 1
       FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RETURN 0;
  END IF;

  SELECT e.plan INTO v_plan
  FROM public.business_entitlements e
  WHERE e.business_id = p_business_id;

  RETURN CASE COALESCE(v_plan, 'free')
    WHEN 'free' THEN 0
    WHEN 'starter' THEN 1
    WHEN 'growth' THEN 2
    WHEN 'professional' THEN 2
    WHEN 'pro' THEN 2
    WHEN 'scale' THEN 3
    WHEN 'enterprise' THEN 3
    ELSE 0
  END;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.can_access_module(
  p_business_id UUID,
  p_module_key TEXT
)
RETURNS TABLE(
  can_access BOOLEAN,
  entitled BOOLEAN,
  ready BOOLEAN,
  min_tier INTEGER,
  current_tier INTEGER
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth, extensions, pg_temp
AS $fn$
DECLARE
  v_min_tier INTEGER;
  v_ready BOOLEAN;
  v_current_tier INTEGER;
BEGIN
  IF auth.role() IS DISTINCT FROM 'service_role'
     AND NOT EXISTS (
       SELECT 1
       FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RETURN QUERY SELECT false, false, false, NULL::INTEGER, NULL::INTEGER;
    RETURN;
  END IF;

  SELECT m.min_plan_tier INTO v_min_tier
  FROM public.module_plan_tiers m
  WHERE m.module_key = p_module_key;

  IF v_min_tier IS NULL THEN
    RETURN QUERY SELECT false, false, false, NULL::INTEGER, NULL::INTEGER;
    RETURN;
  END IF;

  SELECT COALESCE(s.ready, false) INTO v_ready
  FROM public.module_status s
  WHERE s.module_key = p_module_key;

  v_current_tier := public.resolve_plan_tier(p_business_id);

  RETURN QUERY SELECT
    (v_current_tier >= v_min_tier) AND COALESCE(v_ready, false),
    (v_current_tier >= v_min_tier),
    COALESCE(v_ready, false),
    v_min_tier,
    v_current_tier;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.list_accessible_modules(p_business_id UUID)
RETURNS TABLE(module_key TEXT, ready BOOLEAN, entitled BOOLEAN)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, auth, extensions, pg_temp
AS $fn$
DECLARE
  v_tier INTEGER;
BEGIN
  IF auth.role() IS DISTINCT FROM 'service_role'
     AND NOT EXISTS (
       SELECT 1
       FROM public.get_current_staff() cs
       WHERE cs.business_id = p_business_id
     ) THEN
    RETURN;
  END IF;

  v_tier := public.resolve_plan_tier(p_business_id);

  RETURN QUERY
  SELECT t.module_key,
         COALESCE(s.ready, false) AS ready,
         (v_tier >= t.min_plan_tier) AS entitled
  FROM public.module_plan_tiers t
  LEFT JOIN public.module_status s ON s.module_key = t.module_key
  WHERE COALESCE(s.ready, false)
    AND (v_tier >= t.min_plan_tier);
END;
$fn$;

-- PostgreSQL grants EXECUTE to PUBLIC on new functions by default. Remove that
-- default exposure explicitly, then grant only the intended API roles.
REVOKE ALL ON FUNCTION public.resolve_plan_tier(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_access_module(UUID, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_accessible_modules(UUID) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.resolve_plan_tier(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.can_access_module(UUID, TEXT) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_accessible_modules(UUID) TO authenticated, service_role;

-- Fail migration if any function definition loses its membership guard or
-- explicit security-definer search path during future edits.
DO $verify$
DECLARE
  v_def TEXT;
  v_fn REGPROCEDURE;
BEGIN
  FOREACH v_fn IN ARRAY ARRAY[
    'public.resolve_plan_tier(uuid)'::REGPROCEDURE,
    'public.can_access_module(uuid,text)'::REGPROCEDURE,
    'public.list_accessible_modules(uuid)'::REGPROCEDURE
  ] LOOP
    SELECT pg_get_functiondef(v_fn) INTO v_def;
    IF position('get_current_staff' IN v_def) = 0
       OR position('SECURITY DEFINER' IN upper(v_def)) = 0
       OR position('search_path' IN lower(v_def)) = 0 THEN
      RAISE EXCEPTION 'Module gate membership guard verification failed for %', v_fn;
    END IF;
    IF has_function_privilege('anon', v_fn, 'EXECUTE')
       OR NOT has_function_privilege('authenticated', v_fn, 'EXECUTE')
       OR NOT has_function_privilege('service_role', v_fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'Module gate EXECUTE grants are not restricted correctly for %', v_fn;
    END IF;
  END LOOP;
END;
$verify$;
