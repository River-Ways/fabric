-- New River Ways platform operators must be provisioned with MFA required.
-- Existing roster entries are not silently changed here: their enrollment and
-- recovery readiness must be checked before tightening their assurance policy.
BEGIN;

CREATE OR REPLACE FUNCTION public.control_plane_set_riverways_admin(
  p_user_id uuid,
  p_active boolean DEFAULT true
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF auth.role() IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  IF p_active THEN
    INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
    VALUES (p_user_id, true, true)
    ON CONFLICT (user_id)
    DO UPDATE SET
      active = true,
      mfa_required = true,
      updated_at = now();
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
  'Service-role-only control-plane bridge. Newly activated River Ways platform operators are provisioned with MFA required; existing roster entries are not bulk-modified by this migration.';

COMMIT;
