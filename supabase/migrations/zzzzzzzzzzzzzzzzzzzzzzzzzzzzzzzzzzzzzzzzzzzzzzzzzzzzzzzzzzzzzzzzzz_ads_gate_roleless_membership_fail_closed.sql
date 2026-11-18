-- Ads Gate follow-up: roleless JWT claims must never inherit server-side access.
--
-- The prior invitation closure removed the anonymous invite overload and
-- tenant-wide invite-token disclosure. This final membership-predicate
-- closure addresses the separate F3/F4 roleless-claims defect reproduced on
-- the Ads Gate candidate: a claims value such as '{}' was incorrectly treated
-- as a server-side session by both shared predicates.
--
-- This filename sorts after the candidate's existing 65-z invite closure so
-- no later migration can restore the fail-open predicate.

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

COMMENT ON FUNCTION public.is_business_member(uuid) IS
  'True only for a member of the business. Server-side sessions (claims unset, or an explicit non-client role) are authorized by design; a claims value that is set but carries no sub and no role fails closed.';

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

COMMENT ON FUNCTION public.has_business_role(uuid, text[]) IS
  'True only when the caller holds one of p_roles in the business. Server-side sessions (claims unset, or an explicit non-client role) are authorized by design; a claims value that is set but carries no sub and no role fails closed.';
