-- Simulate the legacy production River Ways roster and the old UUID
-- overload before migrations run. The versioned MFA bridge must replace this
-- default-argument signature safely while preserving the protected roster.
\set ON_ERROR_STOP on
CREATE SCHEMA IF NOT EXISTS platform;
CREATE TABLE IF NOT EXISTS platform.riverways_admins (
  user_id uuid PRIMARY KEY,
  active boolean NOT NULL DEFAULT true,
  mfa_required boolean NOT NULL DEFAULT true
);
ALTER TABLE platform.riverways_admins ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE platform.riverways_admins FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_riverways_admin(p_user_id uuid DEFAULT auth.uid())
RETURNS boolean
LANGUAGE sql
SECURITY DEFINER
SET search_path = platform, auth, pg_temp
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM platform.riverways_admins
    WHERE user_id = p_user_id AND active IS TRUE
  );
$function$;
REVOKE ALL ON FUNCTION public.is_riverways_admin(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin(uuid) TO authenticated;
