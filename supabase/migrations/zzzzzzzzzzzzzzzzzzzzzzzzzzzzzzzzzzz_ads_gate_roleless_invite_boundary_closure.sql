-- Ads Gate: close the legacy invite takeover and roleless-claims authorization boundary.
-- Forward-only closure based on the current main migration chain.
-- This intentionally does not import the older, much broader PR #697 migration.

-- F1: the original 5-argument invite RPC can create auth.users and staff rows
-- from caller-supplied identity fields. The product uses only the canonical
-- authenticated accept_invite(text,text) entry point.
DROP FUNCTION IF EXISTS public.accept_invite(text, uuid, text, text, text);
DROP FUNCTION IF EXISTS public.accept_invite(text, text, uuid);

REVOKE ALL ON FUNCTION public.accept_invite(text, text) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_invite(text, text) TO authenticated;

-- F2: remove the historical OR TRUE policy. Only owner/admin/manager users
-- may enumerate pending invite tokens inside their own business.
DROP POLICY IF EXISTS "Invites viewable by token or business" ON public.invites;
DROP POLICY IF EXISTS invites_select_tenant_scoped ON public.invites;
DROP POLICY IF EXISTS "Owners/managers manage invites" ON public.invites;

CREATE POLICY "Owners/managers manage invites"
  ON public.invites
  FOR ALL
  TO authenticated
  USING (
    business_id IN (
      SELECT cs.business_id
      FROM public.get_current_staff() cs
      WHERE cs.role IN ('owner', 'admin', 'manager')
    )
  )
  WITH CHECK (
    business_id IN (
      SELECT cs.business_id
      FROM public.get_current_staff() cs
      WHERE cs.role IN ('owner', 'admin', 'manager')
    )
  );

CREATE POLICY invites_select_tenant_scoped
  ON public.invites
  FOR SELECT
  TO authenticated
  USING (
    used = false
    AND (expires_at IS NULL OR expires_at > now())
    AND business_id IN (
      SELECT cs.business_id
      FROM public.get_current_staff() cs
      WHERE cs.role IN ('owner', 'admin', 'manager')
    )
  );

-- F3/F4: claims that are present but contain neither sub nor a trusted role
-- are malformed client context, not a server-side session. Preserve the
-- intentional no-JWT (trigger/cron/migration) and explicit service-role paths.
CREATE OR REPLACE FUNCTION public.jwt_is_server_side_session()
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
  WITH claims AS (
    SELECT
      current_setting('request.jwt.claims', true) AS raw,
      COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb AS j
  )
  SELECT
    (SELECT raw FROM claims) IS NULL
    OR COALESCE((SELECT j->>'role' FROM claims), '') NOT IN ('', 'anon', 'authenticated');
$function$;

REVOKE ALL ON FUNCTION public.jwt_is_server_side_session() FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.jwt_is_server_side_session() TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_business_member(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
  WITH claims AS (
    SELECT
      current_setting('request.jwt.claims', true) AS raw,
      COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb AS j
  )
  SELECT CASE
    WHEN p_business_id IS NULL THEN false
    WHEN (SELECT j->>'sub' FROM claims) IS NOT NULL THEN
      EXISTS (
        SELECT 1
        FROM public.get_current_accessible_businesses() ab
        WHERE ab.business_id = p_business_id
      )
    WHEN (SELECT raw FROM claims) IS NULL THEN true
    WHEN COALESCE((SELECT j->>'role' FROM claims), '') NOT IN ('', 'anon', 'authenticated')
      THEN true
    ELSE false
  END;
$function$;

REVOKE ALL ON FUNCTION public.is_business_member(uuid) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_business_member(uuid) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.has_business_role(p_business_id uuid, p_roles text[])
RETURNS boolean
LANGUAGE sql
STABLE
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
  WITH claims AS (
    SELECT
      current_setting('request.jwt.claims', true) AS raw,
      COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb AS j
  )
  SELECT CASE
    WHEN p_business_id IS NULL THEN false
    WHEN (SELECT j->>'sub' FROM claims) IS NOT NULL THEN
      EXISTS (
        SELECT 1
        FROM public.get_current_staff() cs
        WHERE cs.business_id = p_business_id
          AND cs.role = ANY(p_roles)
      )
    WHEN (SELECT raw FROM claims) IS NULL THEN true
    WHEN COALESCE((SELECT j->>'role' FROM claims), '') NOT IN ('', 'anon', 'authenticated')
      THEN true
    ELSE false
  END;
$function$;

REVOKE ALL ON FUNCTION public.has_business_role(uuid, text[]) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.has_business_role(uuid, text[]) TO authenticated, service_role;

-- F6: the obsolete four-argument bootstrap function trusts caller-supplied
-- email/password and has no auth.uid() binding. Keep it server-side only.
DO $do$
BEGIN
  IF to_regprocedure('public.bootstrap_business(text,text,text,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.bootstrap_business(text,text,text,text) FROM anon, PUBLIC, authenticated;
    GRANT EXECUTE ON FUNCTION public.bootstrap_business(text,text,text,text) TO service_role;
  END IF;

  -- The current three-argument bootstrap path validates auth.uid() internally;
  -- retain its authenticated product contract while removing anonymous access.
  IF to_regprocedure('public.bootstrap_business(text,text,uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.bootstrap_business(text,text,uuid) FROM anon, PUBLIC;
    GRANT EXECUTE ON FUNCTION public.bootstrap_business(text,text,uuid) TO authenticated, service_role;
  END IF;
END
$do$;
