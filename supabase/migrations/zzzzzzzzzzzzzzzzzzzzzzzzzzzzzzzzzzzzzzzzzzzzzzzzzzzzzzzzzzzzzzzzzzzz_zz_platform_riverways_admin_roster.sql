-- Canonical, non-Data-API roster for River Ways platform administrators.
-- Customers and business owners must never receive platform-admin access.
-- Only the service-role-only control-plane RPC may change this roster.
BEGIN;
CREATE SCHEMA IF NOT EXISTS platform;
REVOKE ALL ON SCHEMA platform FROM PUBLIC, anon, authenticated;
CREATE TABLE IF NOT EXISTS platform.riverways_admins (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  active boolean NOT NULL DEFAULT true,
  mfa_required boolean NOT NULL DEFAULT true,
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS riverways_admins_user_id_uidx
  ON platform.riverways_admins (user_id);
ALTER TABLE platform.riverways_admins ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE platform.riverways_admins
  FROM PUBLIC, anon, authenticated, service_role;
ALTER TABLE platform.riverways_admins ALTER COLUMN mfa_required SET DEFAULT true;
CREATE OR REPLACE FUNCTION public.control_plane_set_riverways_admin(
  p_user_id uuid, p_active boolean DEFAULT true
)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, platform, auth, pg_temp
AS $function$
BEGIN
  IF COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'role'
       IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'unauthorized' USING ERRCODE = '42501';
  END IF;
  IF p_active THEN
    INSERT INTO platform.riverways_admins (user_id, active, mfa_required)
    VALUES (p_user_id, true, true)
    ON CONFLICT (user_id)
    DO UPDATE SET active = true, mfa_required = true, updated_at = now();
  ELSE
    UPDATE platform.riverways_admins SET active = false, updated_at = now()
     WHERE user_id = p_user_id;
  END IF;
  RETURN true;
END;
$function$;
REVOKE ALL ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.control_plane_set_riverways_admin(uuid, boolean)
  TO service_role;
DO $verify$
BEGIN
  IF has_schema_privilege('anon', 'platform', 'USAGE')
     OR has_schema_privilege('authenticated', 'platform', 'USAGE')
     OR has_table_privilege('anon', 'platform.riverways_admins', 'SELECT')
     OR has_table_privilege('authenticated', 'platform.riverways_admins', 'SELECT')
     OR has_table_privilege('service_role', 'platform.riverways_admins', 'SELECT')
     OR has_table_privilege('service_role', 'platform.riverways_admins', 'INSERT')
     OR has_table_privilege('service_role', 'platform.riverways_admins', 'UPDATE')
     OR has_table_privilege('service_role', 'platform.riverways_admins', 'DELETE') THEN
    RAISE EXCEPTION 'River Ways platform-admin roster is exposed outside its SECURITY DEFINER bridge';
  END IF;
  IF has_function_privilege('anon', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'platform-admin bridge grants are not service_role-only';
  END IF;
  IF EXISTS (SELECT 1 FROM platform.riverways_admins WHERE active IS TRUE AND mfa_required IS NOT TRUE) THEN
    RAISE EXCEPTION 'active River Ways platform administrators must have MFA required before certification';
  END IF;
END;
$verify$;
COMMIT;
