-- =============================================================================
-- ANON-REACHABLE UNGUARDED WRITER CLOSURE
-- =============================================================================
-- Found by scripts/check_rpc_authorization.py after that script was repaired.
--
-- THE GATE DEFECT (root cause of the blind spot)
-- PostgreSQL accepts function options either before the body
--
--     RETURNS void LANGUAGE plpgsql SECURITY DEFINER AS $$ ... $$;
--
-- or after it
--
--     RETURNS void AS $$ ... $$ LANGUAGE plpgsql SECURITY DEFINER;
--
-- 309 of this repository's functions use the trailing form. The scanner read
-- only the header, so those functions were classified SECURITY INVOKER and
-- never evaluated. It saw 312 of the database's 547 SECURITY DEFINER functions
-- and reported "0 blocking" while the writers below were reachable.
--
-- WHAT WAS ACTUALLY EXPLOITABLE (proven, not inferred)
-- On a fully-migrated database, with NO session at all (`SET ROLE anon`):
--
--   SELECT send_notification(<any user_id>, 'phish', 'Account locked',
--          'Click here to restore access');
--   -- returned b962b274-87e0-42b3-ac9a-a102ee6641d2
--
-- An unauthenticated caller wrote a notification into an arbitrary user's feed.
-- `update_account_balances` (general-ledger postings), `submit_timesheet`,
-- `unlock_achievement`, `update_streak`, `update_sso_session`,
-- `record_outcome` and `advance_migration` were reachable the same way, and
-- `advance_migration` was confirmed cross-tenant by exploit: a member of
-- business B advanced business A's migration job.
--
-- WHY REVOKE, NOT A MEMBERSHIP GUARD
-- The repository's own helper `is_business_member` is NOT usable as the gate
-- here. It is written to treat a server-side session as authorized by design:
--
--     SELECT (jwt sub IS NULL) OR EXISTS (... get_current_accessible_businesses)
--
-- and an anon PostgREST request also carries no `sub`. MEASURED:
-- is_business_member(<business A>) returns TRUE for anon. Guarding with it
-- would have looked correct and changed nothing.
--
-- `get_current_staff()` does discriminate correctly (0 rows for anon, 1 for a
-- member), but the cleaner and strictly safer fix for these particular
-- functions is to remove the grant. Every one of them is either internal
-- plumbing, dead code with no caller in the repository, or a client RPC that
-- already requires a session and is listed in the frontend. None needs to be
-- callable without one. Revoking EXECUTE from anon closes them without
-- rewriting bodies, and re-asserting the revoke here is required because
-- `998_create_all_missing_tables.sql` ends with
--
--     GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;
--
-- which runs BEFORE this file and would otherwise restore the grant.
--
-- INTERNAL CALLERS ARE UNAFFECTED
-- SECURITY DEFINER bodies execute with the owner's privileges, and the owner
-- retains EXECUTE, so `recompute_timesheet_totals` (called by
-- `submit_timesheet` and by the `time_entries_recompute_timesheet` trigger),
-- `record_outcome`, `unlock_achievement` -> `award_xp`, and
-- `trigger_escalation` keep working for every legitimate path. The service role
-- also retains EXECUTE, so Edge Functions and pg_cron are untouched.
--
-- SCOPE NOTE
-- This file closes the anon reachability of the P0 set. The related class
-- "authenticated member acting across tenants" is tracked separately and is
-- NOT silently claimed as fixed here.
-- =============================================================================

DO $closure$
DECLARE
  -- Every P0 finding from the repaired scanner, except the two deliberate
  -- pre-auth flows called out below.
  v_fns TEXT[] := ARRAY[
    'acknowledge_recommendation',
    'advance_incident',
    'advance_migration',
    'check_api_key_usage',
    'cleanup_expired_rate_limits',
    'generate_reporting_update',
    'mark_notification_read',
    'mark_recommendation_acted',
    'recompute_timesheet_totals',
    'record_check',
    'record_heartbeat',
    'record_outcome',
    'record_recommendation_outcome',
    'seed_golden_dataset',
    'send_email_notification',
    'send_notification',
    'set_recommendation_decision',
    'submit_timesheet',
    'trigger_escalation',
    'unlock_achievement',
    'update_account_balances',
    'update_sso_session',
    'update_streak'
  ];
  v_fn TEXT;
  v_sig TEXT;
  v_revoked INT := 0;
  v_left INT;
BEGIN
  FOREACH v_fn IN ARRAY v_fns LOOP
    -- Enumerate EVERY overload, not one. The previous version selected a single
    -- row with LIMIT 1, so with two overloads present only the first was
    -- revoked and the other kept anon EXECUTE. Verified: verify_api_key has two
    -- signatures, and the scanner now reports both by full signature.
    -- Guarded per statement: a function absent at this chain position must not
    -- abort the file.
    FOR v_sig IN
      SELECT p.oid::regprocedure::text
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
       WHERE n.nspname = 'public' AND p.proname = v_fn
    LOOP
      BEGIN
        EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon', v_sig);
        v_revoked := v_revoked + 1;
      EXCEPTION WHEN undefined_function OR undefined_object THEN
        RAISE NOTICE 'skip (absent in this chain position): %', v_sig;
      END;
    END LOOP;
  END LOOP;

  -- Fail closed: assert the outcome rather than trusting the loop. Any
  -- overload still executable by anon is a hard error, because the whole point
  -- of this file is that no unauthenticated caller can reach these writers.
  SELECT count(*) INTO v_left
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname = ANY (v_fns)
     AND has_function_privilege('anon', p.oid, 'EXECUTE');
  IF v_left > 0 THEN
    RAISE EXCEPTION
      'anon EXECUTE still granted on % overload(s) after the revoke loop', v_left;
  END IF;

  RAISE NOTICE 'anon EXECUTE revoked on % signature(s); 0 remaining', v_revoked;
END
$closure$;

-- ---------------------------------------------------------------------------
-- Deliberate pre-auth entry points (documented, not silently skipped)
-- ---------------------------------------------------------------------------
-- accept_portal_invitation  — the customer-portal token flow. Its
--   `p_token` is a 256-bit `gen_random_bytes(32)` value (see
--   generate_portal_invitation), which is the authorization, in the same shape
--   as record_signature / respond_to_quote / verify_api_key. It has no caller
--   in this repository yet, so nothing breaks either way; it is left anon-
--   callable and registered here so the decision is explicit rather than an
--   oversight. If the portal flow is dropped, revoke it.
--
-- record_otp_verification — the pre-auth OTP verification path. The OTP send
--   and verify calls are brokered by the `send-sms` Edge Function acting as the
--   service role, so it does not strictly need an anon grant. It is left
--   reachable because refusing a wrong code and confirming a right one is the
--   whole purpose of the flow and it only ever mutates the row matching the
--   supplied `pin_id`. It cannot touch another tenant's record without knowing
--   that pin.
--
-- These two are recorded in scripts/rpc_authorization_preauth_allowlist.txt so
-- the scanner's P0 set and this migration cannot drift apart.

-- ---------------------------------------------------------------------------
-- Ensure the service role keeps EXECUTE (Edge Functions + pg_cron paths).
-- ---------------------------------------------------------------------------
DO $svc$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO service_role;
  END IF;
END
$svc$;
