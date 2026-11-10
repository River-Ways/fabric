-- Ads Gate closure: anonymous cross-tenant invite acceptance + invite-token
-- disclosure + the fail-open membership predicate.
--
-- Three findings were reproduced against THIS candidate's own migration chain
-- on a fresh postgres:15 (468/468 migrations applied), with real role switches
-- (SET LOCAL ROLE + request.jwt.claims). Reproductions are in
-- tests/database/50_ads_gate_accept_invite_tenant_closure.sql.
--
-- Sorts after zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql
-- (29 z's vs 27) so nothing re-grants after it.

-- ---------------------------------------------------------------------------
-- F1 (CRITICAL) — anon-executable accept_invite overload with no caller check.
--
-- Two dead overloads carried no authorization at all:
--
--   accept_invite(text, text, uuid)             -- 002_frontend_compat.sql
--   accept_invite(text, uuid, text, text, text) -- 001_initial_schema.sql
--
-- Reproduced on the candidate: the 5-arg overload holds a PUBLIC grant, so
-- `anon` inherits EXECUTE. Given any pending invite token, an unauthenticated
-- caller received a staff row in the invite's tenant at the invite's role
-- (observed: role=owner), the invite was consumed, and — because the body runs
--
--   INSERT INTO auth.users (email, encrypted_password, ...)
--   VALUES (p_email, p_password_hash, ...)
--   ON CONFLICT (email) DO UPDATE SET encrypted_password = EXCLUDED.encrypted_password
--
-- — the password of ANY existing account could be overwritten (observed:
-- ORIGINAL -> ATTACKER-CHOSEN-PW), since p_email is never checked against the
-- invite. The product calls only the canonical 2-arg form
-- (src/pages/Join.tsx -> accept_invite(p_token, p_staff_name)), which verifies
-- the invited email against auth.uid(), so both overloads are dead code.
-- ---------------------------------------------------------------------------
DO $do$
DECLARE
  v_sig  TEXT;
  v_sigs TEXT[] := ARRAY[
    'public.accept_invite(text,text,uuid)',
    'public.accept_invite(text,uuid,text,text,text)'
  ];
BEGIN
  FOREACH v_sig IN ARRAY v_sigs LOOP
    IF to_regprocedure(v_sig) IS NOT NULL THEN
      EXECUTE format('DROP FUNCTION %s', v_sig);
    END IF;
  END LOOP;
END
$do$;

-- The canonical 2-arg form is a browser-only flow: keep authenticated, drop
-- anon and PUBLIC.
DO $do$
BEGIN
  IF to_regprocedure('public.accept_invite(text,text)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.accept_invite(text,text) FROM anon, PUBLIC';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.accept_invite(text,text) TO authenticated';
  END IF;
END
$do$;

-- ---------------------------------------------------------------------------
-- F2 (HIGH) — the invites SELECT policy ended in "OR TRUE".
--
-- 001_initial_schema.sql created it as
--   USING (used = false AND expires_at > now()
--          AND (business_id IN (SELECT business_id FROM get_current_staff()) OR TRUE))
-- The trailing "OR TRUE" made the tenant predicate dead, so every
-- authenticated user could read every tenant's live invite token.
-- Reproduced on the candidate: a member of a DIFFERENT tenant read the
-- victim's live token. Chained with F1 that is a two-step takeover.
--
-- Replaced with the tenant-scoped predicate only. The join page's token lookup
-- goes through the SECURITY DEFINER get_invite_info / validate_invite_token
-- functions, which are unaffected.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "Invites viewable by token or business" ON public.invites;
DROP POLICY IF EXISTS invites_select_tenant_scoped ON public.invites;
CREATE POLICY invites_select_tenant_scoped ON public.invites
  FOR SELECT TO authenticated
  USING (
    used = false
    AND (expires_at IS NULL OR expires_at > now())
    AND business_id IN (SELECT cs.business_id FROM public.get_current_staff() cs)
  );

-- ---------------------------------------------------------------------------
-- F3 (HIGH) — is_business_member treated roleless claims as server-side.
--
-- The predicate authorized the caller whenever the JWT had no "sub" and a role
-- that was not anon/authenticated. A claims value that was set but carried
-- neither (empty string / "{}") satisfied that test, so every function whose
-- only guard is is_business_member accepted an arbitrary business id.
-- Reproduced on the candidate: with claims "{}", is_business_member(<victim>)
-- returned true and assert_business_access(<victim>) passed, while a real
-- member of another tenant was correctly denied — so the guarded intelligence
-- RPCs returned the victim tenant's data.
--
-- Re-declared fail-closed:
--   * sub present                             -> membership only
--   * no sub AND claims never set             -> server-side session -> allow
--   * no sub AND an explicit non-client role  -> service-role JWT   -> allow
--   * no sub AND claims set but roleless      -> DENY
-- ---------------------------------------------------------------------------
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
        SELECT 1 FROM public.get_current_accessible_businesses() ab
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
