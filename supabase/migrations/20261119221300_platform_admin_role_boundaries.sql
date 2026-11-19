-- Separate platform-admin read access from privileged write authority.
-- The analyst role can view approved operational dashboards but cannot change
-- administrator allowlists, incidents, thresholds, or on-call contacts.

BEGIN;

CREATE OR REPLACE FUNCTION public.is_platform_admin_operator()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT CASE
    WHEN auth.role() = 'service_role' THEN TRUE
    ELSE EXISTS (
      SELECT 1
      FROM public.platform_admins AS pa
      WHERE pa.user_id = auth.uid()
        AND pa.is_active IS TRUE
        AND pa.role IN ('owner', 'admin')
    )
    AND (auth.jwt() ->> 'aal') = 'aal2'
  END;
$function$;

REVOKE ALL ON FUNCTION public.is_platform_admin_operator() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_platform_admin_operator() TO authenticated, service_role;

-- Preserve read-only access for active analysts, but reserve allowlist access
-- and mutation for platform owners/admins.
DROP POLICY IF EXISTS "platform_admins_read" ON public.platform_admins;
DROP POLICY IF EXISTS "platform_admins_write" ON public.platform_admins;

CREATE POLICY "platform_admins_read"
  ON public.platform_admins
  FOR SELECT
  TO authenticated
  USING (public.is_platform_admin_operator());

CREATE POLICY "platform_admins_write"
  ON public.platform_admins
  FOR ALL
  TO authenticated
  USING (public.is_platform_admin_operator())
  WITH CHECK (public.is_platform_admin_operator());

-- Update only the four known mutation RPCs. Fail the migration if the expected
-- guard is missing; this prevents silent partial hardening after source drift.
DO $harden$
DECLARE
  v_name text;
  v_definition text;
  v_count integer;
BEGIN
  FOREACH v_name IN ARRAY ARRAY[
    'delete_platform_oncall',
    'update_platform_incident',
    'update_platform_threshold',
    'upsert_platform_oncall'
  ] LOOP
    v_count := 0;
    FOR v_definition IN
      SELECT pg_get_functiondef(p.oid)
      FROM pg_proc AS p
      JOIN pg_namespace AS n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND p.proname = v_name
        AND p.prosecdef
    LOOP
      IF position('is_platform_admin()' IN v_definition) = 0 THEN
        RAISE EXCEPTION 'Expected platform-admin authorization guard missing from %', v_name;
      END IF;

      v_definition := replace(
        v_definition,
        'is_platform_admin()',
        'is_platform_admin_operator()'
      );
      EXECUTE v_definition;
      v_count := v_count + 1;
    END LOOP;

    IF v_count <> 1 THEN
      RAISE EXCEPTION 'Expected exactly one SECURITY DEFINER overload for %, found %', v_name, v_count;
    END IF;
  END LOOP;
END
$harden$;

COMMENT ON FUNCTION public.is_platform_admin_operator()
  IS 'Authorizes platform owner/admin write operations only. Analysts receive read-only dashboard access through is_platform_admin().';

COMMIT;
