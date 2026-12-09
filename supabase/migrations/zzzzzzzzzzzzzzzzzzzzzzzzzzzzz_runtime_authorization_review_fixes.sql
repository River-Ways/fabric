-- Runtime authorization review fixes.
--
-- Closes five findings from the independent read-only security review of PR
-- #692 (reviewer conversation 28f7c65f…). Each was reproduced on a fresh
-- postgres:15 database before this file was written; the reproductions are in
-- tests/database/49_runtime_authorization_review_regressions.sql.
--
-- Sorts after zzzzzzzzzzzzzzzzzzzzzzzzzzzz_runtime_tenant_authorization_closure.sql
-- (29 z's vs 28) so nothing re-grants after it.

-- ---------------------------------------------------------------------------
-- T1/T2 (CRITICAL) — legacy unguarded accept_invite overloads.
--
-- Two dead overloads carried no caller check and were reachable by anon AND
-- authenticated (the 5-arg one held a PUBLIC grant, so anon inherited EXECUTE):
--
--   accept_invite(text, text, uuid)            -- 002_frontend_compat.sql
--   accept_invite(text, uuid, text, text, text) -- 001_initial_schema.sql
--
-- Reproduced: an authenticated user who is a member of NO business called the
-- 5-arg form with a victim tenant's pending invite and received an admin staff
-- row (is_member_before=false -> role_in_victim_tenant=admin). Called with an
-- empty claim set and the victim's email it also overwrote that existing
-- auth.users password (ORIGINAL -> ATTACKER_PW), because the body does
--   INSERT INTO auth.users (...) ON CONFLICT (email)
--     DO UPDATE SET encrypted_password = EXCLUDED.encrypted_password.
--
-- The product calls only the canonical 2-arg form:
--   src/pages/Join.tsx -> supabase.rpc('accept_invite', { p_token, p_staff_name })
-- so the overloads are dead code and are dropped outright.
-- ---------------------------------------------------------------------------
DO $do$
DECLARE
  v_sig TEXT;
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
-- anon and PUBLIC. It already verifies the invited email against auth.uid().
DO $do$
BEGIN
  IF to_regprocedure('public.accept_invite(text,text)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.accept_invite(text,text) FROM anon, PUBLIC';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.accept_invite(text,text) TO authenticated';
  END IF;
END
$do$;

-- ---------------------------------------------------------------------------
-- T3 (HIGH) — invites SELECT policy ended in "OR TRUE".
--
-- 001_initial_schema.sql:184 created the policy as
--   USING (used = false AND expires_at > now()
--          AND (business_id IN (SELECT business_id FROM get_current_staff()) OR TRUE))
-- The trailing "OR TRUE" made the tenant predicate dead, so every
-- authenticated user could read every tenant's live invite token.
-- Reproduced: a member of no business read another tenant's
-- SECURITY-VICTIM-TOKEN. Chained with T1 that is a two-step takeover.
--
-- Replaced with the tenant-scoped predicate only. The token lookup path used by
-- the join page goes through the SECURITY DEFINER get_invite_info /
-- validate_invite_token functions, which are unaffected.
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
-- T5 (HIGH) — is_business_member treated roleless claims as server-side.
--
-- The predicate allowed the caller through whenever the JWT had no "sub" and a
-- role that was not anon/authenticated. A claims value that was set but carried
-- neither sub nor role (empty string / "{}") satisfied that test, so every
-- function whose only guard is is_business_member accepted an arbitrary
-- business id. Reproduced: with claims set to '', is_business_member(<victim>)
-- returned true and get_active_time_entry leaked another tenant's row.
--
-- Re-declared fail-closed:
--   * no sub AND claims never set          -> genuine server-side (service
--     role connection, cron, trigger) -> allow
--   * no sub AND an explicit non-client role in the claims (service_role JWT
--     used by edge functions) -> allow
--   * no sub AND claims set but roleless    -> DENY
--   * sub present                           -> membership only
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
