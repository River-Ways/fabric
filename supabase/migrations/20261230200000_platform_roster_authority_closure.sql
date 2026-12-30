-- Make the protected platform-schema roster the single source of truth
-- for River Ways platform-operator authorization.
--
-- The legacy public.riverways_admins table is an email allowlist from the
-- original implementation. The control-plane roster is platform.riverways_admins
-- keyed by auth user ID and active state. Business owners/admins are never
-- platform admins by virtue of their tenant role.
BEGIN;

CREATE OR REPLACE FUNCTION public.is_riverways_admin()
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_user_id uuid;
  v_aal text;
BEGIN
  v_user_id := auth.uid();
  v_aal := auth.jwt()->>'aal';

  -- Fail closed if there is no authenticated subject or the protected
  -- control-plane roster has not been provisioned in this environment.
  IF v_user_id IS NULL
     OR to_regclass('platform.riverways_admins') IS NULL THEN
    RETURN false;
  END IF;

  RETURN EXISTS (
    SELECT 1
      FROM platform.riverways_admins AS roster
     WHERE roster.user_id = v_user_id
       AND roster.active IS TRUE
       AND (roster.mfa_required IS NOT TRUE OR v_aal = 'aal2')
  );
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.is_riverways_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin() TO authenticated, service_role;

COMMENT ON FUNCTION public.is_riverways_admin() IS
  'Platform-operator authorization from the active platform.riverways_admins user-ID roster only. Enforces AAL2 when the roster requires MFA; fails closed when the subject or protected roster is absent. Tenant roles and legacy public email allowlists do not grant platform access.';

-- Preserve the existing application-facing helper name, but delegate it to
-- the canonical user-ID roster check rather than the legacy email allowlist.
CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT COALESCE(public.is_riverways_admin(), false);
$function$;

REVOKE EXECUTE ON FUNCTION public.is_platform_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_platform_admin() TO authenticated, service_role;

COMMIT;
