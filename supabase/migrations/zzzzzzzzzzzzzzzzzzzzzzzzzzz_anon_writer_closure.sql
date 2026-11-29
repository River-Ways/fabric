-- =============================================================================
-- Anon-reachable unguarded writer closure (batch found by the repaired scanner)
-- =============================================================================
-- 20261023130000 fixed two defects in scripts/check_rpc_authorization.py:
--   1. it keyed definitions by BARE NAME, so only the last overload of a name
--      was ever audited;
--   2. an UNVERIFIED finding did not block, so a supplied-but-unreachable DB
--      URL made every finding advisory and the gate printed "no blocking".
--
-- With both fixed and a live schema connected, the gate reports five
-- SECURITY DEFINER writers that are executable by `anon` with no authorization
-- check at all. RLS does not apply to a SECURITY DEFINER body, so an
-- unauthenticated caller reaches straight through:
--
--   bootstrap_business      creates a business, owner and staff row from
--                           caller-supplied name/email/password_hash
--   rsvp_event              writes an event registration's RSVP status
--   award_xp_with_streak    writes XP, streak, level and XP history
--   update_user_engagement  writes a user's engagement/session record
--   record_decision_learning writes organisational-memory learning records
--
-- None of the five needs an unauthenticated caller. Checked before revoking:
-- three are called from the app, always by a signed-in user
-- (GamificationContext, eventTracker, DecisionReviewCard), and two have no
-- caller in src/ or supabase/functions/ at all. A revoke therefore changes no
-- working path -- it only removes the exposure. If a public RSVP surface is
-- ever built it must be a dedicated, rate-limited RPC granted to anon
-- deliberately, not this table writer.
--
-- This file sorts last on purpose. `998_create_all_missing_tables.sql` runs
-- `GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated`, and any
-- revoke in an earlier migration is undone by it.
--
-- SCOPE NOTE (recorded, not silently accepted): award_xp_with_streak and
-- update_user_engagement take `p_user_id` from the caller. A signed-in user
-- can therefore pass ANOTHER user's id and write their XP or engagement
-- record. The callers always pass their own id, so this is not reachable from
-- the UI, but it is a real cross-user write. Fixing it means redeclaring the
-- atomic XP/streak/level logic, which is not a change to make inside a
-- pre-ads freeze without the owner of that function reviewing it. Recorded
-- here so it is not lost; the anon exposure -- the P0 -- is closed now.
-- =============================================================================

\set ON_ERROR_STOP on

DO $closure$
DECLARE
  v_fns TEXT[] := ARRAY[
    'bootstrap_business',
    'rsvp_event',
    'award_xp_with_streak',
    'update_user_engagement',
    'record_decision_learning'
  ];
  v_sig     TEXT;
  v_revoked INT := 0;
  v_left    INT;
BEGIN
  -- Every overload, by identity signature. A name-level revoke would miss the
  -- second overload of a name, which is exactly the defect repaired in the
  -- enumeration loop this mirrors.
  FOR v_sig IN
    SELECT p.oid::regprocedure::text
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public' AND p.proname = ANY (v_fns)
  LOOP
    BEGIN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon', v_sig);
      v_revoked := v_revoked + 1;
    EXCEPTION WHEN undefined_function OR undefined_object THEN
      RAISE NOTICE 'skip (absent in this chain position): %', v_sig;
    END;
  END LOOP;

  -- The three app-called writers must remain reachable by a signed-in user.
  FOR v_sig IN
    SELECT p.oid::regprocedure::text
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
     WHERE n.nspname = 'public'
       AND p.proname IN ('award_xp_with_streak','update_user_engagement',
                         'record_decision_learning')
  LOOP
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', v_sig);
  END LOOP;

  -- Fail closed: assert the outcome rather than trusting the loop.
  SELECT count(*) INTO v_left
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname = ANY (v_fns)
     AND has_function_privilege('anon', p.oid, 'EXECUTE');
  IF v_left > 0 THEN
    RAISE EXCEPTION
      'anon EXECUTE still granted on % signature(s) after the revoke loop', v_left;
  END IF;

  RAISE NOTICE 'anon writer closure: % signature(s) revoked, 0 anon-reachable', v_revoked;
END
$closure$;
