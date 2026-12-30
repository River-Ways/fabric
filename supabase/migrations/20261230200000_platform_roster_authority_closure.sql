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
BEGIN
  v_user_id := auth.uid();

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
  );
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.is_riverways_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin() TO authenticated, service_role;

COMMENT ON FUNCTION public.is_riverways_admin() IS
  'Platform-operator authorization from the active platform.riverways_admins user-ID roster only. Fails closed when the subject or protected roster is absent; tenant roles and legacy public email allowlists do not grant platform access.';

COMMIT;
