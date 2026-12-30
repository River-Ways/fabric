-- Restore the documented internal-caller path for tenant RPCs.
--
-- The original tenant RPC closure states that database-side callers (postgres,
-- pg_cron, migrations) and service-role Edge Functions have no end-user JWT
-- subject and are authorized by design. Its implementation delegated every
-- call to is_business_member(), which rejects auth.uid() IS NULL. This broke
-- internal event-bus work such as link_entities() and is caught by
-- tests/database/16_cross_module_journeys.sql.
--
-- Do not use current_user for this distinction: SECURITY DEFINER changes it
-- to the function owner. session_user remains the authenticated database
-- connection role, while auth.role() identifies a PostgREST service-role JWT.
-- A JWT with an end-user sub always follows the membership check below.
CREATE OR REPLACE FUNCTION public.assert_business_access(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
BEGIN
  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF auth.uid() IS NULL THEN
    IF session_user IN ('postgres', 'supabase_admin', 'service_role')
       OR auth.role() = 'service_role' THEN
      RETURN;
    END IF;

    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.assert_business_access(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.assert_business_access(uuid) TO authenticated, service_role;
