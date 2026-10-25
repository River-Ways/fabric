-- ============================================================================
-- 54 — gamification RPC ambiguity
-- ============================================================================
-- `award_xp_with_streak` and `check_achievements` declare OUT parameters whose
-- names collide with columns they select, without a `#variable_conflict`
-- directive. PL/pgSQL then resolves the bare name as the variable and aborts:
--
--     ERROR: column reference "xp_total" is ambiguous
--
-- Both have app callers, so the failure is a runtime break, not a warning:
--
--   award_xp_with_streak   src/lib/GamificationContext.tsx:270  (awardXP)
--   check_achievements     reached through awardXP -> achievement unlock
--
-- The fix is the idiom already used by `refresh_business_metrics` and
-- `run_integrity_scan`: `#variable_conflict use_column`.
--
-- GROUP 1 asserts the directive is present, so a later `create or replace` that
-- drops it is caught here rather than in the browser.
-- GROUPS 2 and 3 exercise both functions end to end, which is what actually
-- catches the ambiguity: an unexercised function looks healthy in the catalog.
--
-- GROUP 5 is the negative control: it recreates the function without the
-- directive, shows the call then aborts with an ambiguity error, and relies on
-- the transaction rollback to restore the repaired definition. Without it,
-- GROUPS 2-3 could pass while asserting nothing about the defect.
--
-- Every assertion fails loudly. Run with ON_ERROR_STOP=1.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/54_gamification_rpc_ambiguity.sql
-- ============================================================================

\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- GROUP 1 — the directive is present on both functions
-- ---------------------------------------------------------------------------
DO $g1$
DECLARE
  v_missing text;
  v_n int;
BEGIN
  SELECT string_agg(p.proname, ', ' ORDER BY p.proname) INTO v_missing
    FROM pg_proc p
   WHERE p.pronamespace = 'public'::regnamespace
     AND p.proname IN ('award_xp_with_streak', 'check_achievements')
     AND p.prosrc NOT LIKE '%#variable_conflict%';

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: % lacks #variable_conflict and will raise "ambiguous" at runtime', v_missing;
  END IF;

  SELECT count(*) INTO v_n
    FROM pg_proc
   WHERE pronamespace = 'public'::regnamespace
     AND proname IN ('award_xp_with_streak', 'check_achievements');

  IF v_n <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: expected both functions to exist, found %', v_n;
  END IF;

  RAISE NOTICE 'ok: both gamification functions carry the conflict directive';
END
$g1$;

-- ---------------------------------------------------------------------------
-- GROUP 2 — award_xp_with_streak runs, lazily creates the row, and accumulates
-- ---------------------------------------------------------------------------
DO $g2$
DECLARE
  v_uid    uuid := 'f6000000-0000-0000-0000-000000000001';
  v_rec    record;
  v_total  int;
  v_rows   int;
  v_hist   int;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_uid, 'gamification-54@example.com');

  -- No user_xp row exists yet: the function must create it.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  SET LOCAL ROLE authenticated;
  SELECT * INTO v_rec FROM public.award_xp_with_streak(v_uid, 25, 'probe', 'probe');
  RESET ROLE;

  IF v_rec.xp_total IS DISTINCT FROM 25 THEN
    RAISE EXCEPTION 'TEST FAIL: award returned xp_total=%, expected 25', v_rec.xp_total;
  END IF;
  IF v_rec.level IS NULL OR v_rec.streak_days IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: award returned NULL level/streak';
  END IF;
  IF v_rec.streak_days <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: first award set streak_days=%, expected 1', v_rec.streak_days;
  END IF;

  SELECT count(*), max(xp_total) INTO v_rows, v_total
    FROM public.user_xp WHERE user_id = v_uid;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: user_xp holds % rows, expected 1', v_rows;
  END IF;
  IF v_total IS DISTINCT FROM 25 THEN
    RAISE EXCEPTION 'TEST FAIL: persisted xp_total=%, expected 25', v_total;
  END IF;

  SELECT count(*) INTO v_hist FROM public.xp_history WHERE user_id = v_uid;
  IF v_hist <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: xp_history holds % rows, expected 1', v_hist;
  END IF;

  -- A second award accumulates on the same row.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  SELECT * INTO v_rec FROM public.award_xp_with_streak(v_uid, 5, 'probe2', 'probe');
  RESET ROLE;

  SELECT count(*), max(xp_total) INTO v_rows, v_total
    FROM public.user_xp WHERE user_id = v_uid;
  IF v_rows <> 1 OR v_total IS DISTINCT FROM 30 THEN
    RAISE EXCEPTION 'TEST FAIL: after second award rows=% total=%, expected 1 and 30', v_rows, v_total;
  END IF;

  RAISE NOTICE 'ok: award_xp_with_streak runs, lazily creates the row, and accumulates 25 -> 30';
END
$g2$;

-- ---------------------------------------------------------------------------
-- GROUP 3 — check_achievements runs and reports an unlocked achievement
-- ---------------------------------------------------------------------------
DO $g3$
DECLARE
  v_uid uuid := 'f6000000-0000-0000-0000-000000000002';
  v_n   int;
  v_key text;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_uid, 'gamification-54b@example.com');

  -- A 3-day streak is the unlock condition.
  INSERT INTO public.user_xp (user_id, xp_total, level, streak_days, longest_streak)
  VALUES (v_uid, 10, 1, 3, 3);

  IF NOT EXISTS (SELECT 1 FROM public.achievements WHERE key = 'streak_3') THEN
    RAISE EXCEPTION 'TEST FAIL: the streak_3 achievement row is missing, so the unlock path cannot be asserted';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_n FROM public.check_achievements(v_uid);
  RESET ROLE;

  -- The call must not abort (that is the ambiguity check); with a 3-day streak
  -- it should also report the unlock.
  IF v_n < 1 THEN
    RAISE EXCEPTION 'TEST FAIL: check_achievements returned % rows for a 3-day streak', v_n;
  END IF;

  SELECT a.key INTO v_key
    FROM public.achievements a
   WHERE a.key = 'streak_3'
     AND a.id IN (SELECT achievement_id FROM public.user_achievements WHERE user_id = v_uid);
  IF v_key IS DISTINCT FROM 'streak_3' THEN
    RAISE EXCEPTION 'TEST FAIL: streak_3 was not recorded as unlocked';
  END IF;

  RAISE NOTICE 'ok: check_achievements runs and unlocked streak_3';
END
$g3$;

-- ---------------------------------------------------------------------------
-- GROUP 4 — authorization is unchanged by the repair
-- ---------------------------------------------------------------------------
DO $g4$
DECLARE
  v_uid    uuid := 'f6000000-0000-0000-0000-000000000003';
  v_other  uuid := 'f6000000-0000-0000-0000-000000000004';
  v_caught boolean := false;
  v_rec    record;
  v_msg    text;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_uid, 'gamification-54c@example.com');
  INSERT INTO auth.users (id, email) VALUES (v_other, 'gamification-54d@example.com');
  INSERT INTO public.user_xp (user_id, xp_total, level, streak_days, longest_streak)
  VALUES (v_other, 0, 1, 0, 0);

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);
  BEGIN
    SET LOCAL ROLE authenticated;
    SELECT * INTO v_rec FROM public.award_xp_with_streak(v_other, 10, 'probe', NULL);
    RESET ROLE;
  EXCEPTION WHEN OTHERS THEN
    -- The guard raises with the default P0001 errcode and the message
    -- 'Not authorized'. Assert the reason, not just that something failed: an
    -- ambiguity error here would otherwise satisfy a bare WHEN OTHERS and hide
    -- the very defect this suite exists to catch.
    GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
    IF v_msg = 'Not authorized' THEN
      v_caught := true;
    ELSE
      RAISE EXCEPTION 'TEST FAIL: cross-user award aborted for the wrong reason: %', v_msg;
    END IF;
  END;

  IF NOT v_caught THEN
    RAISE EXCEPTION 'TEST FAIL: awarding XP to another user was not refused';
  END IF;

  RAISE NOTICE 'ok: cross-user XP award is still refused after the repair';
END
$g4$;

-- ---------------------------------------------------------------------------
-- GROUP 5 — NEGATIVE CONTROL: the suite detects the ambiguity when present
-- ---------------------------------------------------------------------------
-- Recreate award_xp_with_streak WITHOUT the directive. The GROUP 2 call shape
-- must then abort with an ambiguity error. If it does not, the suite is vacuous.
-- The transaction rolls back, so the repaired definition is untouched.
DO $g5$
DECLARE
  v_uid    uuid := 'f6000000-0000-0000-0000-000000000005';
  v_rec    record;
  v_caught boolean := false;
  v_msg    text;
BEGIN
  CREATE OR REPLACE FUNCTION public.award_xp_with_streak(p_user_id uuid,p_xp_amount integer,p_action text,p_description text default null)
  RETURNS TABLE(xp_total integer,level integer,streak_days integer,longest_streak integer,last_active_date date,leveled_up boolean)
  LANGUAGE plpgsql SECURITY DEFINER SET search_path='pg_catalog','public','pg_temp' AS $b$
  declare v_current_xp integer:=0; v_new_xp integer; v_streak integer:=0; v_longest integer:=0; v_last date; v_today date:=current_date;
  begin
    if auth.uid() is null or p_user_id is distinct from auth.uid() then raise exception 'Not authorized'; end if;
    insert into public.user_xp(user_id,xp_total,level,streak_days,longest_streak,last_active_date) values(p_user_id,0,1,0,0,null) on conflict(user_id) do nothing;
    select xp_total,streak_days,longest_streak,last_active_date into v_current_xp,v_streak,v_longest,v_last from public.user_xp where user_id=p_user_id for update;
    v_new_xp:=coalesce(v_current_xp,0)+p_xp_amount;
    return query select v_new_xp,1,v_streak,v_longest,v_today,false;
  end; $b$;

  INSERT INTO auth.users (id, email) VALUES (v_uid, 'gamification-54e@example.com');
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  BEGIN
    SET LOCAL ROLE authenticated;
    SELECT * INTO v_rec FROM public.award_xp_with_streak(v_uid, 10, 'probe', NULL);
    RESET ROLE;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_msg = MESSAGE_TEXT;
    IF v_msg LIKE '%ambiguous%' THEN
      v_caught := true;
    ELSE
      RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: aborted for an unexpected reason: %', v_msg;
    END IF;
  END;

  IF NOT v_caught THEN
    RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: the un-directived function did not raise an ambiguity error, so GROUPS 2-3 prove nothing';
  END IF;

  RAISE NOTICE 'ok: negative control — without the directive the call aborts with an ambiguity error';
END
$g5$;

ROLLBACK;
