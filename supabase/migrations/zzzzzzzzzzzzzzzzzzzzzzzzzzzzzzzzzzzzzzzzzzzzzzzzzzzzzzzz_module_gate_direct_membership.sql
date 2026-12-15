-- Module visibility is an operational capability, not an organization-scope
-- discovery permission. Both module RPCs must verify one direct active staff
-- identity in the requested business before revealing plan/readiness results.
-- Keep these functions SECURITY INVOKER so staff RLS remains in force.

CREATE OR REPLACE FUNCTION public.can_access_module(
  p_business_id uuid,
  p_module_key text
)
RETURNS TABLE(
  can_access boolean,
  entitled boolean,
  ready boolean,
  min_tier integer,
  current_tier integer
)
LANGUAGE plpgsql
STABLE
SET search_path = pg_catalog, public, auth
AS $function$
DECLARE
  v_min_tier integer;
  v_ready boolean;
  v_current_tier integer;
  v_membership_count integer;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL THEN
    RETURN QUERY SELECT false, false, false, NULL::integer, NULL::integer;
    RETURN;
  END IF;

  SELECT count(*)
    INTO v_membership_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_membership_count <> 1 THEN
    RETURN QUERY SELECT false, false, false, NULL::integer, NULL::integer;
    RETURN;
  END IF;

  SELECT m.min_plan_tier
    INTO v_min_tier
  FROM public.module_plan_tiers m
  WHERE m.module_key = p_module_key;

  IF v_min_tier IS NULL THEN
    RETURN QUERY SELECT false, false, false, NULL::integer, NULL::integer;
    RETURN;
  END IF;

  SELECT COALESCE(s.ready, false)
    INTO v_ready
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
$function$;

CREATE OR REPLACE FUNCTION public.list_accessible_modules(p_business_id uuid)
RETURNS TABLE(module_key text, ready boolean, entitled boolean)
LANGUAGE plpgsql
STABLE
SET search_path = pg_catalog, public, auth
AS $function$
DECLARE
  v_tier integer;
  v_membership_count integer;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL THEN
    RETURN;
  END IF;

  SELECT count(*)
    INTO v_membership_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_membership_count <> 1 THEN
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
$function$;

REVOKE ALL ON FUNCTION public.can_access_module(uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.list_accessible_modules(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_access_module(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.list_accessible_modules(uuid) TO authenticated;

DO $verify$
DECLARE
  v_single text;
  v_batch text;
BEGIN
  SELECT pg_get_functiondef('public.can_access_module(uuid,text)'::regprocedure)
    INTO v_single;
  SELECT pg_get_functiondef('public.list_accessible_modules(uuid)'::regprocedure)
    INTO v_batch;

  IF position('AUTH.UID()' IN upper(v_single)) = 0
     OR position('V_MEMBERSHIP_COUNT <> 1' IN upper(v_single)) = 0
     OR position('COALESCE(S.ACTIVE, TRUE)' IN upper(v_single)) = 0
     OR position('COALESCE(S.IS_ACTIVE, TRUE)' IN upper(v_single)) = 0
     OR position('AUTH.UID()' IN upper(v_batch)) = 0
     OR position('V_MEMBERSHIP_COUNT <> 1' IN upper(v_batch)) = 0 THEN
    RAISE EXCEPTION 'Module access RPCs do not enforce one direct active business membership';
  END IF;

  IF has_function_privilege('anon', 'public.can_access_module(uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.list_accessible_modules(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.can_access_module(uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.list_accessible_modules(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Module access RPC grants are not authenticated-only';
  END IF;
END;
$verify$;
