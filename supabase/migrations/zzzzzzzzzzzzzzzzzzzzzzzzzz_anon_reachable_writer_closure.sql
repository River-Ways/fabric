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

    -- Replay convergence for authenticated EXECUTE.
    --
    -- The blanket 998 grant (GRANT EXECUTE ON ALL FUNCTIONS ... TO authenticated)
    -- sorts BEFORE this file, so on pass B every function here starts out
    -- authenticated-executable. The revoke loop above only touches anon, so a
    -- function with no explicit authenticated grant of its own ends up
    -- authenticated=true on pass B but authenticated=false on pass A -- a replay
    -- state divergence the replay-safety gate reports as function_attribute_drift.
    --
    -- check_api_key_usage is the observed case. It is internal plumbing: no
    -- frontend reference, no edge-function call, and no migration grants it
    -- authenticated EXECUTE. Removing the blanket-derived grant is therefore the
    -- converged, least-privilege state -- not a functional removal.
    --
    -- Scoped deliberately to one function this file can prove is callerless. Do
    -- not widen to the whole v_fns list: several entries (submit_timesheet,
    -- mark_notification_read) carry an explicit authenticated grant and are
    -- reachable from the client; revoking those would be a regression.
    FOR v_sig IN
      SELECT p.oid::regprocedure::text
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
       WHERE n.nspname = 'public'
         AND p.proname = 'check_api_key_usage'
    LOOP
      BEGIN
        EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated', v_sig);
      EXCEPTION WHEN undefined_function OR undefined_object THEN
        RAISE NOTICE 'skip (absent in this chain position): %', v_sig;
      END;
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
    -- Negative control for the converged state above: if any future migration
    -- re-grants authenticated on this callerless function, replay must fail
    -- rather than silently diverge again.
    IF to_regprocedure('public.check_api_key_usage(uuid)') IS NOT NULL
       AND has_function_privilege('authenticated', 'public.check_api_key_usage(uuid)', 'EXECUTE') THEN
      RAISE EXCEPTION
        'writer closure failed: authenticated can execute check_api_key_usage(uuid)';
    END IF;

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
-- The service role needs no re-grant here, and must NOT get a blanket one.
-- ---------------------------------------------------------------------------
-- An earlier revision of this file did
--   GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO service_role;
-- which was wrong twice over:
--
--   1. It was gratuitous. Every revoke above names `FROM PUBLIC, anon` only --
--      nothing here ever touches service_role, and 998's blanket grant names
--      authenticated only, so service_role's EXECUTE survives this file
--      untouched. The re-grant protected nothing.
--   2. It actively BROKE a fail-closed boundary. platform_ops() and
--      riverways_platform_analytics() authorize through is_platform_admin() /
--      is_riverways_admin(), which read auth.uid() from the JWT. A service_role
--      caller carries no JWT, so the guard can only ever return its
--      "unauthorized" branch -- EXECUTE can never lead to an authorized call.
--      tests/database/39_platform_ops_dashboard_rpc_access.sql asserts that
--      service_role does NOT hold EXECUTE on either function, and this file
--      sorts after every other zzz closure, so the blanket grant silently won.
--      Observed: suite 39 failed with "service_role must not hold EXECUTE on
--      platform_ops()". Removing the blanket restores the invariant and suite
--      39 passes.
--
-- Do not reintroduce it. If a future function genuinely needs a service_role
-- call path, grant it by identity signature, in that function's own migration.
--
-- No service_role assertion is made here, deliberately. The invariant that
-- service_role must not hold EXECUTE on platform_ops() /
-- riverways_platform_analytics() belongs to the migration that defines those
-- functions and their grants (#594's 20261020120000_platform_ops_dashboard_rpc_access
-- + tests/database/39_platform_ops_dashboard_rpc_access.sql), not to a generic
-- writer closure. Asserting it here made this file fail to apply on a chain
-- that does not contain that migration, which is a false negative on the
-- branch's own database: the branch simply never revoked the grant, so
-- asserting absence of a revoke that never happened is meaningless.
--
-- The defect being fixed is that this file USED TO GRANT service_role in bulk.
-- Not granting is the whole fix. Do not add the grant back, and do not add an
-- assertion for a grant this file never touches.
