-- Enforce native Supabase MFA for every privileged platform operation.
-- Identity helpers are used only to decide whether an admin must enroll/challenge.
-- Authorization helpers require the authenticated JWT to carry aal2.

BEGIN;

CREATE OR REPLACE FUNCTION public.is_platform_admin_identity()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.platform_admins AS pa
    WHERE pa.user_id = auth.uid()
      AND pa.is_active IS TRUE
  );
$function$;

REVOKE ALL ON FUNCTION public.is_platform_admin_identity() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_platform_admin_identity() TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT CASE
    WHEN auth.role() = 'service_role' THEN TRUE
    ELSE public.is_platform_admin_identity()
      AND (auth.jwt() ->> 'aal') = 'aal2'
  END;
$function$;

REVOKE ALL ON FUNCTION public.is_platform_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_platform_admin() TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_riverways_admin_identity()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM platform.riverways_admins AS a
    WHERE a.user_id = auth.uid()
      AND a.active IS TRUE
  );
$function$;

REVOKE ALL ON FUNCTION public.is_riverways_admin_identity() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin_identity() TO authenticated, service_role;

-- Do not allow a caller to pass another administrator's user ID to this
-- authorization function. Every active Riverways administrator must satisfy
-- native Supabase MFA, even if an old row has mfa_required=false.
UPDATE platform.riverways_admins
SET mfa_required = TRUE,
    updated_at = now()
WHERE active IS TRUE
  AND mfa_required IS DISTINCT FROM TRUE;

CREATE OR REPLACE FUNCTION public.is_riverways_admin(p_user_id uuid DEFAULT auth.uid())
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT CASE
    WHEN auth.role() = 'service_role' THEN TRUE
    ELSE p_user_id = auth.uid()
      AND public.is_riverways_admin_identity()
      AND (auth.jwt() ->> 'aal') = 'aal2'
  END;
$function$;

REVOKE ALL ON FUNCTION public.is_riverways_admin(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin(uuid) TO authenticated, service_role;

COMMENT ON FUNCTION public.is_platform_admin_identity()
  IS 'Identifies the current active platform administrator. This is not an authorization grant; privileged actions require is_platform_admin() and AAL2.';
COMMENT ON FUNCTION public.is_platform_admin()
  IS 'Authorizes the current active platform administrator only when the Supabase JWT assurance level is aal2. Service-role automation remains supported.';
COMMENT ON FUNCTION public.is_riverways_admin_identity()
  IS 'Identifies the current active Riverways administrator. This is not an authorization grant; privileged actions require is_riverways_admin() and AAL2.';
COMMENT ON FUNCTION public.is_riverways_admin(uuid)
  IS 'Authorizes only the current active Riverways administrator and requires AAL2. Caller-supplied user IDs cannot impersonate another administrator.';

COMMIT;
