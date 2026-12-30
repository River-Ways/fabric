-- Final lexicographic migration closure for River Ways platform operator MFA.
--
-- Migration files in this repository are applied in filename order. A
-- timestamped migration is therefore superseded by later z-prefixed closure
-- migrations. Keep this assertion after every existing migration so the
-- effective SECURITY DEFINER body cannot silently regress to the legacy
-- mfa_required=false implementation.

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
  v_jwt_role text;
BEGIN
  v_jwt_role := (NULLIF(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role');

  IF v_jwt_role IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'service_role required' USING ERRCODE = '42501';
  END IF;

  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'operator user id is required' USING ERRCODE = '22004';
  END IF;

  IF p_active IS TRUE THEN
    INSERT INTO platform.riverways_admins AS existing
      (user_id, active, mfa_required, updated_at)
    VALUES
      (p_user_id, true, true, pg_catalog.now())
    ON CONFLICT (user_id)
    DO UPDATE SET
      active = true,
      mfa_required = true,
      updated_at = pg_catalog.now()
    RETURNING mfa_required INTO v_mfa_required;

    IF v_mfa_required IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'platform operator MFA requirement was not persisted'
        USING ERRCODE = '23514';
    END IF;
  ELSE
    UPDATE platform.riverways_admins
       SET active = false,
           updated_at = pg_catalog.now()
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
  'Service-role-only platform operator provisioning. Every new or reactivated operator is provisioned with MFA required; existing roster rows are not bulk-modified.';

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_catalog.pg_get_functiondef(
    'public.control_plane_set_riverways_admin(uuid,boolean)'::regprocedure
  ) INTO v_definition;

  IF position('mfa_required = true' IN v_definition) = 0
     OR position('IS DISTINCT FROM ''service_role''' IN v_definition) = 0
     OR position('SET search_path TO ''''' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'effective platform operator provisioning function lacks MFA, caller-role, or empty-search-path guard';
  END IF;

  IF pg_catalog.has_function_privilege(
       'anon',
       'public.control_plane_set_riverways_admin(uuid,boolean)',
       'EXECUTE'
     )
     OR pg_catalog.has_function_privilege(
       'authenticated',
       'public.control_plane_set_riverways_admin(uuid,boolean)',
       'EXECUTE'
     )
     OR NOT pg_catalog.has_function_privilege(
       'service_role',
       'public.control_plane_set_riverways_admin(uuid,boolean)',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'platform operator provisioning EXECUTE grants are not service-role-only';
  END IF;
END;
$verify$;

COMMIT;
