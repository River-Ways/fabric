-- Final lexicographic migration-order closure for platform operator MFA.
-- The historical migration chain contains later z-prefixed migrations which
-- redefined the provisioning bridge with mfa_required=false. Keep this
-- authoritative implementation after every existing migration filename.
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
DECLARE
  v_mfa_required boolean;
  v_role text;
BEGIN
  v_role := auth.jwt()->>'role';
  IF v_role IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;

  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'platform operator user_id is required' USING ERRCODE = '22004';
  END IF;

  IF p_active IS TRUE THEN
    INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
    VALUES (p_user_id, true, true)
    ON CONFLICT (user_id)
    DO UPDATE SET
      active = EXCLUDED.active,
      mfa_required = EXCLUDED.mfa_required,
      updated_at = now()
    RETURNING mfa_required INTO v_mfa_required;

    IF v_mfa_required IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'platform operator MFA requirement was not persisted';
    END IF;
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
  'Final-order service-role-only control-plane bridge. Newly activated River Ways platform operators are always provisioned with MFA required; existing roster entries are not bulk-modified.';

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.control_plane_set_riverways_admin(uuid,boolean)'::regprocedure
  ) INTO v_definition;

  IF position('VALUES (p_user_id, true, true)' IN v_definition) = 0
     OR position('mfa_required = EXCLUDED.mfa_required' IN v_definition) = 0
     OR position('v_role := auth.jwt()->>''role''' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Final platform operator MFA authority definition is incomplete';
  END IF;
END;
$verify$;

COMMIT;
