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

-- ---------------------------------------------------------------------------
-- F4 (HIGH) — has_business_role carried the SAME fail-open as F3.
--
-- Found by independent review of this fix, not in the original report: the
-- twin predicate kept the pre-fix shape
--   (claims->>'sub') IS NULL OR EXISTS (member with role ...)
-- so a claims value that was set but roleless authorized ANY business id.
-- Reproduced on the fixed tree (before this block): with claims "{}",
-- is_business_member(<victim>) = false but has_business_role(<victim>) = true.
-- It backs 7 RLS policies (handoffs update/delete, messages_delete,
-- chat_messages_delete, approval_levels_manage_admin,
-- user_activity_daily_select_admin, feature_adoption_select_admin) and guards
-- create_invite / can_manage_handoff / grant_business_plan, so the same
-- roleless-session class read another tenant's rows (e.g. feature_adoption).
--
-- Re-declared fail-closed with the identical class logic as is_business_member.
-- ---------------------------------------------------------------------------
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
        SELECT 1 FROM public.get_current_staff() cs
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
  'True only when the caller holds one of p_roles in the business. Server-side sessions (claims unset, or an explicit non-client role) are authorized by design; a claims value that is set but carries no sub and no role fails closed (same rule as is_business_member).';

-- ---------------------------------------------------------------------------
-- F5 (HIGH) — the same fail-open shape, re-implemented inline in three more
-- SECURITY DEFINER functions. Each guards with
--
--   IF (claims->>'sub') IS NOT NULL THEN <membership check> END IF;
--
-- so a claims value that is SET but carries no `sub` (roleless) skips the
-- membership check entirely and the function proceeds as if it were a
-- server-side session. Found by extending the independent review's F4 sweep
-- from predicates to every inline claims guard.
--
-- Reproduced on the fixed tree (before this block), caller = `authenticated`
-- with claims '{}':
--   * set_reporting_manager(<foreign staff>)  -> GUARD SKIPPED; the row was
--     written into the foreign tenant's reporting_structure.
--   * create_portal_session(<foreign invite>) -> GUARD SKIPPED; a portal
--     session token was minted for another tenant's invitation.
--   * save_meeting_decisions(<foreign meeting>) -> GUARD SKIPPED; decisions
--     and actions were written into the foreign tenant's meeting.
--
-- Rather than re-inline the class test three more times, a single helper
-- expresses "the caller is a browser session that must prove membership"
-- (claims carry a `sub`). The server-side classes (claims never set, or an
-- explicit non-client role) keep the by-design bypass.
-- ---------------------------------------------------------------------------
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

COMMENT ON FUNCTION public.jwt_is_server_side_session() IS
  'True only for a session with no client identity: claims never set (triggers, cron, edge as service role) or an explicit non-client role. A claims value that is set but carries no sub and no role is NOT server-side, so an inline "IF NOT <this> THEN <membership check>" runs the check and fails closed for it.';

-- create_portal_session: identical body, membership check now keyed on the
-- helper so roleless claims cannot skip it.
CREATE OR REPLACE FUNCTION public.create_portal_session(p_invitation_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_token TEXT;
  v_business_id UUID;
  v_status TEXT;
BEGIN
  SELECT business_id, status INTO v_business_id, v_status
  FROM public.portal_invitations
  WHERE id = p_invitation_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Invitation not found' USING ERRCODE = 'P0002';
  END IF;

  -- Any client session (including a claims value that is set but roleless)
  -- must prove membership; only a genuinely server-side session may skip it.
  IF NOT public.jwt_is_server_side_session() THEN
    PERFORM 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = v_business_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_status IS DISTINCT FROM 'pending' AND v_status IS DISTINCT FROM 'accepted' THEN
    RAISE EXCEPTION 'Invitation is not active' USING ERRCODE = '22023';
  END IF;

  v_token := encode(gen_random_bytes(32), 'hex');

  INSERT INTO public.portal_sessions (invitation_id, token)
  VALUES (p_invitation_id, v_token);

  RETURN v_token;
END;
$function$;

-- set_reporting_manager: identical body, owner/admin check keyed on the helper.
CREATE OR REPLACE FUNCTION public.set_reporting_manager(
  p_staff_id uuid,
  p_manager_id uuid,
  p_position_title text,
  p_department text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_level INTEGER;
  v_business_id UUID;
BEGIN
  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Unknown staff member.';
  END IF;

  -- Any client session (including a claims value that is set but roleless)
  -- must be owner/admin here; only a genuinely server-side session may skip it.
  IF NOT public.jwt_is_server_side_session() THEN
    PERFORM 1
    FROM public.get_current_staff() gcs
    WHERE gcs.business_id = v_business_id
      AND gcs.role IN ('owner', 'admin');
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Reporting structure changes require owner/admin in this business.';
    END IF;
  END IF;

  -- A reporting line may never cross a tenant boundary.
  IF p_manager_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = p_manager_id AND s.business_id = v_business_id
    ) THEN
      RAISE EXCEPTION 'Manager must belong to the same business.';
    END IF;
  END IF;

  IF p_manager_id IS NULL THEN
    v_level := 0; -- Top level
  ELSE
    SELECT COALESCE(MAX(level), 0) + 1 INTO v_level
    FROM public.reporting_structure
    WHERE staff_id = p_manager_id;
  END IF;

  INSERT INTO public.reporting_structure (business_id, staff_id, manager_id, position_title, department, level)
  VALUES (v_business_id, p_staff_id, p_manager_id, p_position_title, p_department, v_level)
  ON CONFLICT (business_id, staff_id) DO UPDATE SET
    manager_id = p_manager_id,
    position_title = p_position_title,
    department = p_department,
    level = v_level,
    updated_at = NOW();
END;
$function$;

-- save_meeting_decisions: identical body, membership check keyed on the helper.
CREATE OR REPLACE FUNCTION public.save_meeting_decisions(
  p_meeting_id uuid,
  p_decisions jsonb DEFAULT NULL,
  p_actions jsonb DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_business_id UUID;
  v_dec_count INT := 0;
  v_act_count INT := 0;
  v_dec JSONB;
  v_act JSONB;
BEGIN
  SELECT business_id INTO v_business_id FROM public.meetings WHERE id = p_meeting_id;
  IF v_business_id IS NULL THEN
    RETURN jsonb_build_object('error', 'Meeting not found');
  END IF;

  -- Server-side sessions (no JWT: the service role, triggers, cron) are
  -- authorized by design; any client session (including a claims value that is
  -- set but roleless) must be a member of the meeting's business.
  IF NOT public.jwt_is_server_side_session() THEN
    PERFORM 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = v_business_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  -- Decisions
  IF p_decisions IS NOT NULL THEN
    FOR v_dec IN SELECT * FROM jsonb_array_elements(p_decisions) LOOP
      INSERT INTO public.meeting_decisions (business_id, meeting_id, decision_text, rationale, timestamp_ms, status)
      VALUES (v_business_id, p_meeting_id,
        v_dec->>'text', v_dec->>'rationale',
        NULLIF((v_dec->>'timestamp_ms')::bigint, NULL),
        COALESCE(v_dec->>'status', 'decided'));
      v_dec_count := v_dec_count + 1;
    END LOOP;
  END IF;

  -- Actions
  IF p_actions IS NOT NULL THEN
    FOR v_act IN SELECT * FROM jsonb_array_elements(p_actions) LOOP
      INSERT INTO public.meeting_actions (business_id, meeting_id, action_text, assignee_id, due_date, priority, status, timestamp_ms)
      VALUES (v_business_id, p_meeting_id,
        v_act->>'text',
        NULLIF(v_act->>'assignee_id', '')::uuid,
        NULLIF(v_act->>'due_date', '')::date,
        COALESCE(v_act->>'priority', 'medium'),
        COALESCE(v_act->>'status', 'open'),
        NULLIF(v_act->>'timestamp_ms', '')::bigint);
      v_act_count := v_act_count + 1;
    END LOOP;
  END IF;

  RETURN jsonb_build_object(
    'decisions_saved', v_dec_count,
    'actions_saved', v_act_count
  );
END;
$function$;

-- ---------------------------------------------------------------------------
-- F6 (CRITICAL) — anon-executable membership writers with no caller guard.
--
-- Independent review #2 swept every anon-executable SECURITY DEFINER function
-- and found that the F1 fix removed one unauthenticated membership-write path
-- while siblings with the same effect remained reachable. Reproduced on the
-- fixed tree: an unauthenticated caller (`SET ROLE anon`) ran
--
--   select public.bootstrap_business('EvilCorp','Eve','eve@evil.test','PW');
--
-- and received a `businesses` row, an `auth.users` row and a `staff` row with
-- role='owner' -- a complete unauthenticated tenant + owner account creation.
-- The repo's own supabase/security/RPC_ATTACK_MATRIX.md already classifies
-- bootstrap_business (both overloads) and seed_golden_dataset as
-- NO_CALLER_GUARD (P1); they were simply never revoked.
--
-- All of these have ZERO callers in src/, supabase/functions/ and scripts/
-- (verified by grep). bootstrap_business is a dead duplicate of the canonical
-- onboarding RPC create_business_and_owner; seed_golden_dataset is a test
-- fixture; validate_invite_token is a token->details lookup the join page does
-- not use (src/pages/Join.tsx calls get_invite_info). Closing the grant is the
-- minimal fix that removes the client-reachable surface without changing any
-- behavior a caller depends on.
--
-- REVOKEs live in this z-family file, which sorts after the 998 blanket
-- GRANT ... TO authenticated, so the revocation holds.
-- ---------------------------------------------------------------------------
DO $do$
DECLARE
  v_sig TEXT;
BEGIN
  -- bootstrap_business: server-side/admin only. Not anon, not a browser.
  FOREACH v_sig IN ARRAY ARRAY[
    'public.bootstrap_business(text,text,text,text)',
    'public.bootstrap_business(text,text,uuid)'
  ] LOOP
    IF to_regprocedure(v_sig) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM anon, PUBLIC, authenticated', v_sig);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', v_sig);
    END IF;
  END LOOP;

  -- seed_golden_dataset: test fixture, service role only.
  IF to_regprocedure('public.seed_golden_dataset(text)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.seed_golden_dataset(text) FROM anon, PUBLIC, authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.seed_golden_dataset(text) TO service_role';
  END IF;

  -- validate_invite_token: token->details lookup. The join page uses
  -- get_invite_info, so the anonymous surface is removed; authenticated and
  -- service_role keep it.
  IF to_regprocedure('public.validate_invite_token(text)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.validate_invite_token(text) FROM anon, PUBLIC';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.validate_invite_token(text) TO authenticated, service_role';
  END IF;

  -- provision_sso_user: provisions a staff row into the business named by the
  -- sso_connections row. As anon it needs no session, so a leaked or guessed
  -- connection id would be a cross-tenant membership write. No anon caller
  -- exists (the SSO flow is authenticated/service-side).
  IF to_regprocedure('public.provision_sso_user(uuid,text,text,text,jsonb)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.provision_sso_user(uuid,text,text,text,jsonb) FROM anon, PUBLIC';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.provision_sso_user(uuid,text,text,text,jsonb) TO authenticated, service_role';
  END IF;

  -- generate_portal_invitation: derives business_id from get_current_staff(),
  -- so it already no-ops for anon. The anon grant is removed anyway -- the
  -- caller (CustomerPortal.tsx) is authenticated, and a smaller surface is
  -- strictly safer.
  IF to_regprocedure('public.generate_portal_invitation(text,text,boolean,boolean,boolean,boolean)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.generate_portal_invitation(text,text,boolean,boolean,boolean,boolean) FROM anon, PUBLIC';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.generate_portal_invitation(text,text,boolean,boolean,boolean,boolean) TO authenticated, service_role';
  END IF;
END
$do$;

-- ---------------------------------------------------------------------------
-- F7 (HIGH) — clear_active_role had no business scoping (cross-tenant write),
-- and the active-role / accounting writers were anon-executable.
--
-- Independent review #3 reproduced this on the fixed tree:
--   caller = owner of tenant A, target = a staff row in tenant B
--   select public.clear_active_role('<tenant B staff id>');
--   -> tenant B's active_role cleared.  set_active_role has the correct
--   `v_caller.business_id = v_staff.business_id` conjunct; clear_active_role
--   dropped it, so an owner/admin of ANY tenant could clear the active persona
--   of a staff row in another tenant. Both functions are SECURITY DEFINER, so
--   RLS does not stand in the way.
--
-- Same review also reproduced update_account_balances writing another tenant's
-- account_balances when called directly, and noted the active-role RPCs were
-- anon-executable. update_account_balances is invoked internally by the
-- journal-entry trigger (010_accounting.sql), which runs as the table owner and
-- does not need a client grant, so anon/PUBLIC are revoked and authenticated is
-- kept for the existing client surface.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.clear_active_role(p_staff_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_staff RECORD;
  v_caller RECORD;
  v_authorized BOOLEAN := false;
BEGIN
  SELECT * INTO v_staff FROM staff WHERE id = p_staff_id;
  IF NOT FOUND THEN RETURN; END IF;

  -- Membership guard: only the user themselves, or an owner/admin IN THE SAME
  -- BUSINESS, may clear the active persona. The business conjunct is the fix;
  -- without it any tenant's owner could clear any other tenant's staff row.
  SELECT * INTO v_caller FROM get_current_staff();
  IF FOUND THEN
    v_authorized := (v_caller.id = p_staff_id)
      OR (v_caller.business_id = v_staff.business_id AND v_caller.role IN ('owner','admin'));
  END IF;
  IF NOT v_authorized THEN RETURN; END IF;

  UPDATE staff SET active_role = NULL WHERE id = p_staff_id;
END;
$function$;

COMMENT ON FUNCTION public.clear_active_role(uuid) IS
  'Clears the active persona. Server-validated: only the user themselves, or an owner/admin of the SAME business. UX/context only — RLS + staff.role remain the security boundary.';

DO $do$
BEGIN
  -- The active-role RPCs are authenticated-only; anon has no session to key on.
  EXECUTE 'REVOKE ALL ON FUNCTION public.clear_active_role(uuid) FROM anon, PUBLIC';
  EXECUTE 'GRANT EXECUTE ON FUNCTION public.clear_active_role(uuid) TO authenticated, service_role';

  IF to_regprocedure('public.set_active_role(uuid,text)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.set_active_role(uuid,text) FROM anon, PUBLIC';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.set_active_role(uuid,text) TO authenticated, service_role';
  END IF;

  -- Accounting recompute: internal (trigger/service) + authenticated client.
  IF to_regprocedure('public.update_account_balances(uuid)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.update_account_balances(uuid) FROM anon, PUBLIC';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.update_account_balances(uuid) TO authenticated, service_role';
  END IF;
END
$do$;

-- ---------------------------------------------------------------------------
-- F8 (MEDIUM) — remaining anon-executable writers with no caller guard.
-- Independent review #3 swept every anon-executable SECURITY DEFINER writer and
-- named these as still reachable by an unauthenticated caller on the fixed
-- tree (each writes a row with no tenant predicate of its own):
--   send_notification / create_notification -> any user_id (notification
--       injection); advance_incident / advance_migration -> any id (status
--       tampering); record_otp_verification -> any pin_id (OTP status tampering).
-- None has a direct client .rpc() caller: the notification RPCs are invoked by
-- internal SQL (running as the owner) and record_otp_verification by an edge
-- function as the service role. So anon/PUBLIC are revoked; authenticated and
-- service_role keep EXECUTE.
--
-- Reviewed and deliberately NOT revoked (the token IS the credential, so an
-- unauthenticated caller holding it is the intended flow — same shape as the
-- canonical accept_invite): accept_portal_invitation(text),
-- verify_portal_session(text).
-- ---------------------------------------------------------------------------
DO $do$
DECLARE
  fn text;
  sigs text[] := ARRAY[
    'public.send_notification(uuid,text,text,text,jsonb,text)',
    'public.create_notification(uuid,uuid,text,text,notification_category,notification_channel,text,uuid,jsonb,text,text,timestamptz)',
    'public.advance_incident(uuid,text)',
    'public.advance_migration(uuid,text)',
    'public.record_otp_verification(text,boolean)',
    'public.record_check(uuid,text,integer,integer,text,text)',
    'public.notify_critical_recommendation()'
  ];
BEGIN
  FOREACH fn IN ARRAY sigs LOOP
    IF to_regprocedure(fn) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM anon, PUBLIC', fn);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', fn);
    END IF;
  END LOOP;
END
$do$;

-- ---------------------------------------------------------------------------
-- F9 (HIGH) — review #4 falsified the "class closed" claim again, and showed
-- that the F6 DB-wide guard in tests/database/50 was itself broken (R6): the
-- pattern `update[[:space:]]+[a-z_\"]` consumes only ONE character before the
-- table name, so `UPDATE notifications` never matched — the guard only caught
-- INSERT/DELETE. Five UPDATE-only anon writers therefore passed the guard:
--   acknowledge_incident / resolve_incident (any incident id, no tenant
--       predicate — anon could close a victim tenant's incident and force its
--       monitor back to 'up'), record_heartbeat (any heartbeat id),
--   send_email_notification (any notification id), check_api_key_usage (any
--       api_key id), update_user_engagement (any user_id).
-- Anon is revoked on all of them (no client caller: 0 .rpc() refs), and the
-- incident/heartbeat/notification/engagement writers get the same claim-aware
-- tenant guard F5 uses so an authenticated caller cannot substitute a foreign
-- id either. The guard is fail-safe: a server-side session (claims never set)
-- stays authorized by design, exactly like the existing closures.
-- ---------------------------------------------------------------------------
DO $do$
DECLARE
  fn text;
  sigs text[] := ARRAY[
    'public.acknowledge_incident(uuid,text)',
    'public.resolve_incident(uuid,text,text)',
    'public.record_heartbeat(uuid)',
    'public.send_email_notification(uuid)',
    'public.check_api_key_usage(uuid)',
    'public.update_user_engagement(uuid,text,text,integer)',
    'public.update_user_engagement(uuid,text,text,text,integer)'
  ];
BEGIN
  FOREACH fn IN ARRAY sigs LOOP
    IF to_regprocedure(fn) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM anon, PUBLIC', fn);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', fn);
    END IF;
  END LOOP;
END
$do$;

CREATE OR REPLACE FUNCTION public.acknowledge_incident(p_incident_id uuid, p_reason text DEFAULT NULL::text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_business uuid;
  v_claims jsonb := COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb;
BEGIN
  SELECT business_id INTO v_business FROM incidents WHERE id = p_incident_id;
  IF v_business IS NULL THEN RETURN; END IF;

  -- Claim-aware tenant guard (same shape as the F5 closures). Claims set but
  -- no sub => deny; server-side session (claims unset) => allow by design.
  IF (v_claims->>'sub') IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.business_id = v_business) THEN
      RAISE EXCEPTION 'Not authorized for this incident';
    END IF;
  END IF;

  UPDATE incidents
  SET status = 'investigating',
      acknowledged_at = NOW(),
      acknowledged_by = (SELECT id FROM staff WHERE user_id = auth.uid()),
      acknowledged_reason = p_reason
  WHERE id = p_incident_id;

  INSERT INTO incident_timeline (incident_id, entry_type, content, incident_status)
  VALUES (p_incident_id, 'acknowledgment', 'Incident acknowledged', 'investigating');
END;
$function$;

CREATE OR REPLACE FUNCTION public.resolve_incident(p_incident_id uuid, p_resolution_notes text DEFAULT NULL::text, p_root_cause text DEFAULT NULL::text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_business uuid;
  v_claims jsonb := COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb;
BEGIN
  SELECT business_id INTO v_business FROM incidents WHERE id = p_incident_id;
  IF v_business IS NULL THEN RETURN; END IF;

  IF (v_claims->>'sub') IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.business_id = v_business) THEN
      RAISE EXCEPTION 'Not authorized for this incident';
    END IF;
  END IF;

  UPDATE incidents
  SET status = 'resolved',
      resolved_at = NOW(),
      resolved_by = (SELECT id FROM staff WHERE user_id = auth.uid()),
      resolution_notes = p_resolution_notes,
      root_cause = p_root_cause
  WHERE id = p_incident_id;

  UPDATE monitors
  SET status = 'up'
  WHERE id = (SELECT monitor_id FROM incidents WHERE id = p_incident_id);

  INSERT INTO incident_timeline (incident_id, entry_type, content, incident_status)
  VALUES (p_incident_id, 'status_change', 'Incident resolved', 'resolved');
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_heartbeat(p_heartbeat_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_business uuid;
  v_claims jsonb := COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb;
BEGIN
  SELECT business_id INTO v_business FROM heartbeats WHERE id = p_heartbeat_id;
  IF v_business IS NULL THEN RETURN; END IF;

  IF (v_claims->>'sub') IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.business_id = v_business) THEN
      RAISE EXCEPTION 'Not authorized for this heartbeat';
    END IF;
  END IF;

  UPDATE heartbeats
  SET last_heartbeat_at = NOW(),
      next_expected_at = NOW() + (check_interval_seconds || ' seconds')::interval,
      status = 'healthy',
      consecutive_misses = 0
  WHERE id = p_heartbeat_id;

  INSERT INTO heartbeat_logs (heartbeat_id, status, response_time_ms)
  VALUES (p_heartbeat_id, 'ok', 0);
END;
$function$;

CREATE OR REPLACE FUNCTION public.send_email_notification(p_notification_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_notification RECORD;
  v_claims jsonb := COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb;
BEGIN
  SELECT * INTO v_notification FROM notifications WHERE id = p_notification_id;

  IF NOT FOUND OR v_notification.email_sent THEN
    RETURN FALSE;
  END IF;

  -- A user may only send the email for a notification addressed to them.
  IF (v_claims->>'sub') IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.id = v_notification.user_id) THEN
      RAISE EXCEPTION 'Not authorized for this notification';
    END IF;
  END IF;

  UPDATE notifications
  SET email_sent = TRUE, email_sent_at = NOW()
  WHERE id = p_notification_id;

  RETURN TRUE;
END;
$function$;

-- The 5-arg update_user_engagement overload wrote user_engagement for ANY
-- p_user_id (the 4-arg sibling already pins to auth.uid()). Mirror that guard.
CREATE OR REPLACE FUNCTION public.update_user_engagement(p_user_id uuid, p_session_id text, p_event_type text, p_feature_name text DEFAULT NULL::text, p_duration_seconds integer DEFAULT NULL::integer)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_engagement RECORD;
  v_today DATE := CURRENT_DATE;
BEGIN
  -- A caller may only record engagement for themselves; anon (no auth.uid)
  -- is a no-op, matching the 4-arg overload.
  IF auth.uid() IS NULL THEN RETURN; END IF;
  IF p_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'Not authorized' USING errcode = '42501';
  END IF;

  SELECT * INTO v_engagement FROM user_engagement
  WHERE user_id = p_user_id AND session_id = p_session_id;

  IF NOT FOUND THEN
    INSERT INTO user_engagement (user_id, session_id, session_start, last_active_date)
    VALUES (p_user_id, p_session_id, NOW(), v_today)
    ON CONFLICT (user_id) WHERE session_id = p_session_id DO UPDATE SET
      session_start = NOW(),
      last_active_date = v_today;

    SELECT * INTO v_engagement FROM user_engagement
    WHERE user_id = p_user_id;
  END IF;

  CASE p_event_type
    WHEN 'session_end' THEN
      UPDATE user_engagement SET
        session_end = NOW(),
        session_duration_seconds = EXTRACT(EPOCH FROM (NOW() - session_start))::INTEGER,
        updated_at = NOW()
      WHERE user_id = p_user_id AND session_id = p_session_id;
      PERFORM update_user_streak(p_user_id);
      PERFORM update_daily_activity(p_user_id, v_today);
    WHEN 'page_view' THEN
      UPDATE user_engagement SET pages_visited = pages_visited + 1, updated_at = NOW()
      WHERE user_id = p_user_id AND session_id = p_session_id;
    WHEN 'action' THEN
      UPDATE user_engagement SET actions_performed = actions_performed + 1, updated_at = NOW()
      WHERE user_id = p_user_id AND session_id = p_session_id;
    WHEN 'feature_used' THEN
      UPDATE user_engagement SET features_used = array_append(features_used, p_feature_name),
        actions_performed = actions_performed + 1, updated_at = NOW()
      WHERE user_id = p_user_id AND session_id = p_session_id;
    WHEN 'search' THEN
      UPDATE user_engagement SET searches_made = searches_made + 1, updated_at = NOW()
      WHERE user_id = p_user_id AND session_id = p_session_id;
  END CASE;
END;
$function$;

-- check_api_key_usage mutated api_keys.request_count for ANY key id. Guard to
-- the key's business (claim-aware), matching the other closures.
CREATE OR REPLACE FUNCTION public.check_api_key_usage(p_key_id uuid)
RETURNS TABLE(allowed boolean, remaining integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $function$
DECLARE
  v_key RECORD;
  v_today DATE := CURRENT_DATE;
  v_claims jsonb := COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb;
BEGIN
  SELECT * INTO v_key FROM api_keys WHERE id = p_key_id;

  IF NOT FOUND THEN
    RETURN QUERY SELECT FALSE, 0;
    RETURN;
  END IF;

  IF (v_claims->>'sub') IS NOT NULL THEN
    IF NOT EXISTS (SELECT 1 FROM get_current_staff() cs WHERE cs.business_id = v_key.business_id) THEN
      RETURN QUERY SELECT FALSE, 0;
      RETURN;
    END IF;
  END IF;

  IF NOT v_key.is_active THEN
    RETURN QUERY SELECT FALSE, 0;
    RETURN;
  END IF;

  IF v_key.last_used_at IS NULL OR v_key.last_used_at::date < v_today THEN
    UPDATE api_keys SET request_count = 1, last_used_at = NOW() WHERE id = p_key_id;
    RETURN QUERY SELECT TRUE, v_key.rate_limit_daily - 1;
    RETURN;
  END IF;

  IF v_key.request_count >= v_key.rate_limit_daily THEN
    RETURN QUERY SELECT FALSE, 0;
    RETURN;
  END IF;

  UPDATE api_keys SET request_count = request_count + 1, last_used_at = NOW() WHERE id = p_key_id;
  RETURN QUERY SELECT TRUE, v_key.rate_limit_daily - v_key.request_count - 1;
END;
$function$;
