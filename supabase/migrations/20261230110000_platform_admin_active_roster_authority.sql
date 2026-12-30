-- Platform authorization must resolve from the active River Ways user-id roster.
-- The control-plane roster lives outside the public migration chain and is
-- managed only by the service-role bridge. Never fall back to the legacy
-- public.platform_admins email allowlist.
--
-- Dynamic SQL keeps fresh local migration replay valid when the externally
-- managed platform schema is not present. Missing roster => deny, not fallback.
-- Native Supabase MFA AAL2 is required for every privileged browser caller.

BEGIN;

CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, auth, pg_temp
AS $function$
DECLARE
  v_user_id uuid;
  v_active boolean;
BEGIN
  IF COALESCE(auth.jwt() ->> 'role', '') <> 'authenticated'
     OR COALESCE(auth.jwt() ->> 'is_anonymous', 'true') <> 'false' THEN
    RETURN false;
  END IF;

  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RETURN false;
  END IF;

  -- A valid session is not sufficient for platform administration.
  -- Require Supabase's server-verified second-factor assurance claim.
  IF COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
    RETURN false;
  END IF;

  IF to_regclass('platform.riverways_admins') IS NULL THEN
    RETURN false;
  END IF;

  EXECUTE
    'SELECT COALESCE(bool_and(COALESCE(active, false)), false) FROM platform.riverways_admins WHERE user_id = $1'
    INTO v_active
    USING v_user_id;

  RETURN COALESCE(v_active, false);
END;
$function$;

COMMENT ON FUNCTION public.is_platform_admin() IS
  'Authorizes only authenticated AAL2 users present as active user_id entries in the externally managed platform.riverways_admins roster. Missing roster, missing membership, inactive membership, anonymous-auth, subject-only, service-role and AAL1 contexts fail closed. Legacy public.platform_admins email allowlist is not authoritative.';

CREATE OR REPLACE FUNCTION public.is_riverways_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
  SELECT public.is_platform_admin();
$function$;

COMMENT ON FUNCTION public.is_riverways_admin() IS
  'Compatibility alias for the canonical active platform.riverways_admins user-id roster check, including the native AAL2 requirement. It does not authorize through the legacy public.riverways_admins email allowlist.';

-- Preserve the historical UUID-taking signature and its default argument for
-- existing callers. The explicit no-argument overload above is an exact match;
-- the UUID overload itself may only check the caller's own platform status.
CREATE OR REPLACE FUNCTION public.is_riverways_admin(p_user_id uuid DEFAULT auth.uid())
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
BEGIN
  IF p_user_id IS DISTINCT FROM auth.uid() THEN
    RETURN false;
  END IF;

  RETURN public.is_platform_admin();
END;
$function$;

COMMENT ON FUNCTION public.is_riverways_admin(uuid) IS
  'Compatibility overload retains the legacy auth.uid() default for existing callers, but a supplied UUID for another user always returns false; authorization delegates to the permanent-user native AAL2 active-roster gate.';

REVOKE ALL ON FUNCTION public.is_riverways_admin() FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin() TO authenticated;

REVOKE ALL ON FUNCTION public.is_riverways_admin(uuid) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin(uuid) TO authenticated;

REVOKE ALL ON FUNCTION public.is_platform_admin() FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.is_platform_admin() TO authenticated;

COMMENT ON FUNCTION public.builder_dashboard() IS
  'Platform-operator dashboard. Gated by is_platform_admin(), which requires native AAL2 and resolves the authenticated user against the active platform.riverways_admins user-id roster (not a legacy email allowlist and not a business role). Aggregates cross-business metrics only; never returns business names, owner emails, customer data or walled content.';

-- Keep the service-role provisioning bridge aligned with the roster's MFA
-- policy. Every newly activated or reactivated operator must require native
-- MFA; do not let the CI/control-plane bridge create an AAL2-exempt row.
-- Authorize using the JWT role: current_user is the SECURITY DEFINER owner.
CREATE OR REPLACE FUNCTION public.control_plane_set_riverways_admin(
  p_user_id uuid,
  p_active boolean DEFAULT true
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, platform, pg_temp
AS $function$
BEGIN
  IF COALESCE(auth.jwt() ->> 'role', '') <> 'service_role' THEN
    RAISE EXCEPTION 'unauthorized'
      USING ERRCODE = '42501';
  END IF;

  IF p_active IS TRUE THEN
    INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
    VALUES (p_user_id, true, true)
    ON CONFLICT (user_id)
    DO UPDATE SET active = true, mfa_required = true, updated_at = now();
  ELSE
    UPDATE platform.riverways_admins
       SET active = false,
           updated_at = now()
     WHERE user_id = p_user_id;
  END IF;

  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean)
  TO service_role;

COMMENT ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean) IS
  'Service-role-only roster provisioning bridge. Validates the caller JWT role claim because current_user inside SECURITY DEFINER is the function owner. Activates rows with mfa_required=true.';
 
COMMIT;
