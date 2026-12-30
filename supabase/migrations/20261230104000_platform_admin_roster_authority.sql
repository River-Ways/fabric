-- Make the protected River Ways roster the sole source of platform-admin authority.
-- The legacy email allowlist is not an authorization source for the platform.
-- Keep the existing public helper name for application compatibility while
-- delegating its decision to the canonical, server-side roster check.

CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, platform, auth, pg_temp
AS $function$
  SELECT COALESCE(public.is_riverways_admin(auth.uid()), false);
$function$;

REVOKE ALL ON FUNCTION public.is_platform_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_platform_admin() TO authenticated;
