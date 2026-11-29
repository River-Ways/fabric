-- RED TEAM REGRESSION -- cross-user writers and XP award integrity
--
-- Four defects found on PostgreSQL 17 by comparing resolved function bodies
-- (pg_proc.prosrc) rather than migration text or function names. Full evidence:
-- docs/engineering/PG17_CROSS_USER_AND_XP_RECONCILIATION_2026-10-23.md
--
-- 1. update_streak / update_user_streak / 5-arg update_user_engagement took
--    p_user_id and never compared it to auth.uid(), so any authenticated caller
--    could write another user's XP, streak and engagement row.
-- 2. unlock_achievement granted XP outside its ON CONFLICT DO NOTHING guard, so
--    replaying the call re-awarded forever (3 calls -> 1500 XP on a 500 reward).
-- 3. award_xp_with_streak was dead on every call: its RETURNS TABLE output
--    columns shadow the same-named table columns in `select ... into`.
-- 4. The 5-arg engagement overload's ON CONFLICT matched no unique index
--    (42P10) -- dead, and that bug was accidentally masking defect 1.
--
-- The suite asserts BOTH halves: the foreign identity is refused AND the
-- caller's own path still works. A guard that closes the exploit by closing the
-- feature is not a fix, and only the second assertion can detect that.

DO $suite$
DECLARE
  v_a_user   UUID := 'a1111111-0000-0000-0000-00000000000a';
  v_b_user   UUID := 'b2222222-0000-0000-0000-00000000000b';
  v_ach      UUID;
  v_reward   INTEGER;
  v_streak   INTEGER;
  v_last     DATE;
  v_xp       INTEGER;
  v_rows     INTEGER;
  v_blocked  BOOLEAN;
  v_returned INTEGER;
BEGIN
  INSERT INTO auth.users(id, email) VALUES
    (v_a_user, 'xw-a@regression.test'),
    (v_b_user, 'xw-b@regression.test')
  ON CONFLICT DO NOTHING;

  INSERT INTO public.user_xp(user_id, xp_total, level, streak_days,
                             longest_streak, last_active_date)
  VALUES (v_a_user, 0, 1, 0, 0, CURRENT_DATE),
         (v_b_user, 500, 3, 5, 9, CURRENT_DATE - 30)
  ON CONFLICT (user_id) DO UPDATE
    SET xp_total = EXCLUDED.xp_total,
        streak_days = EXCLUDED.streak_days,
        longest_streak = EXCLUDED.longest_streak,
        last_active_date = EXCLUDED.last_active_date;

  DELETE FROM public.user_achievements WHERE user_id IN (v_a_user, v_b_user);
  DELETE FROM public.xp_history WHERE user_id IN (v_a_user, v_b_user);
  DELETE FROM public.user_engagement WHERE user_id IN (v_a_user, v_b_user);

  SELECT id, xp_reward INTO v_ach, v_reward
    FROM public.achievements WHERE xp_reward = 500 LIMIT 1;
  IF v_ach IS NULL THEN
    RAISE EXCEPTION 'FAIL: no 500-XP achievement fixture available';
  END IF;

  -- ---------------------------------------------------------------- defect 1a
  -- A must not be able to move B's streak.
  v_blocked := FALSE;
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a_user, 'role', 'authenticated')::text, TRUE);
  BEGIN
    PERFORM public.update_streak(v_b_user);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: update_streak wrote another user''s streak';
  END IF;

  SELECT streak_days, last_active_date INTO v_streak, v_last
    FROM public.user_xp WHERE user_id = v_b_user;
  IF v_streak <> 5 OR v_last <> CURRENT_DATE - 30 THEN
    RAISE EXCEPTION 'FAIL: B was mutated despite the refusal (streak=%, date=%)',
      v_streak, v_last;
  END IF;

  -- ---------------------------------------------------------------- defect 1b
  -- A must not be able to write B's engagement row through the 5-arg overload.
  v_blocked := FALSE;
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a_user, 'role', 'authenticated')::text, TRUE);
  BEGIN
    PERFORM public.update_user_engagement(v_b_user, 'atk-sess', 'session_end', 'f', 10);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: 5-arg update_user_engagement wrote another user''s row';
  END IF;

  SELECT count(*) INTO v_rows FROM public.user_engagement WHERE user_id = v_b_user;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'FAIL: B gained % engagement row(s)', v_rows;
  END IF;

  -- ----------------------------------------------------------------- defect 2
  -- A must not be able to unlock an achievement on B, nor inflate B's XP.
  v_blocked := FALSE;
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a_user, 'role', 'authenticated')::text, TRUE);
  BEGIN
    PERFORM public.unlock_achievement(v_b_user, v_ach);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: unlock_achievement awarded XP to another user';
  END IF;

  SELECT xp_total INTO v_xp FROM public.user_xp WHERE user_id = v_b_user;
  IF v_xp <> 500 THEN
    RAISE EXCEPTION 'FAIL: B XP changed to % (expected 500)', v_xp;
  END IF;

  -- ---------------------------------------------------- defect 3: dead function
  -- The caller's OWN award must now actually work. Before the fix this raised
  -- 42702 and the frontend swallowed it, so XP was never recorded at all.
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a_user, 'role', 'authenticated')::text, TRUE);
  SELECT xp_total INTO v_returned
    FROM public.award_xp_with_streak(v_a_user, 250, 'regression', 'suite');
  RESET ROLE;
  IF v_returned IS NULL OR v_returned <> 250 THEN
    RAISE EXCEPTION 'FAIL: award_xp_with_streak returned % (expected 250)',
      v_returned;
  END IF;

  -- ------------------------------------------------- defect 2: replay must pay once
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a_user, 'role', 'authenticated')::text, TRUE);
  PERFORM public.unlock_achievement(v_a_user, v_ach);
  PERFORM public.unlock_achievement(v_a_user, v_ach);
  PERFORM public.unlock_achievement(v_a_user, v_ach);
  RESET ROLE;

  SELECT xp_total INTO v_xp FROM public.user_xp WHERE user_id = v_a_user;
  IF v_xp <> 250 + v_reward THEN
    RAISE EXCEPTION
      'FAIL: replay awarded more than once (xp=%, expected=%)',
      v_xp, 250 + v_reward;
  END IF;

  SELECT count(*) INTO v_rows
    FROM public.user_achievements
   WHERE user_id = v_a_user AND achievement_id = v_ach;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'FAIL: % achievement rows (expected 1)', v_rows;
  END IF;

  -- --------------------------------------------- defect 4: own engagement works
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a_user, 'role', 'authenticated')::text, TRUE);
  PERFORM public.update_user_engagement(v_a_user, 'own-sess', 'session_end', 'f', 10);
  RESET ROLE;

  SELECT count(*) INTO v_rows FROM public.user_engagement WHERE user_id = v_a_user;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'FAIL: own engagement write produced % rows (expected 1)', v_rows;
  END IF;

  -- ------------------------------------------------------------------ anon
  v_blocked := FALSE;
  SET ROLE anon;
  PERFORM set_config('request.jwt.claims',
    json_build_object('role', 'anon')::text, TRUE);
  BEGIN
    PERFORM public.update_streak(v_b_user);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: anon could call update_streak';
  END IF;

  -- ---------------------------------------------------------------- teardown
  DELETE FROM public.user_achievements WHERE user_id IN (v_a_user, v_b_user);
  DELETE FROM public.xp_history WHERE user_id IN (v_a_user, v_b_user);
  DELETE FROM public.user_engagement WHERE user_id IN (v_a_user, v_b_user);
  DELETE FROM public.user_xp WHERE user_id IN (v_a_user, v_b_user);
  DELETE FROM auth.users WHERE id IN (v_a_user, v_b_user);

  RAISE NOTICE 'CROSS-USER WRITER AND XP INTEGRITY SUITE PASS';
END
$suite$;
