-- ============================================================================
-- 58 — signup, XP and learning initialization WITH the production-only
--      `on_auth_user_created_defaults` trigger present
-- ============================================================================
-- WHY THIS EXISTS
-- Production carries a trigger on auth.users that no migration defines:
--
--     on_auth_user_created_defaults -> public.handle_new_user_defaults()
--
-- Companion suite 53 proves the trigger's *absence* is survivable: the release
-- candidate builds a database without it, and signup, XP initialization and
-- learning initialization all work through lazy-create paths. Its GROUP 1
-- asserts the trigger is absent, so it is void wherever the trigger exists.
--
-- That leaves the other half unproven. Nothing in the reviewed apply set drops
-- the trigger (no migration contains `DROP TRIGGER ... ON auth.users`, and no
-- migration defines handle_new_user_defaults), so a converged production keeps
-- it. A production that retains the trigger is therefore the state the real
-- payment will run against, and no suite covered it.
--
-- This suite is that proof. It creates a faithful replica of the production
-- trigger, then runs the same signup and initialization path 53 runs, asserting
-- the operations still behave — specifically that they tolerate the two rows
-- the trigger pre-creates rather than assuming those rows are absent:
--
--   award_xp_with_streak()  inserts `on conflict(user_id) do nothing`, then
--                           UPDATEs. A pre-created row is updated, not duplicated.
--   increment_user_learning()  is UPDATE-only. A pre-created row is required for
--                           it to have an effect at all.
--
-- Both tables carry UNIQUE (user_id), so a duplicate would raise rather than
-- silently accumulate. GROUP 3 and GROUP 4 assert exactly one row survives.
--
-- GROUP 6 is the negative control: it drops the trigger and shows the
-- pre-creation stops, proving the trigger — not some other path — produced the
-- rows GROUP 2 asserts.
--
-- The two suites together cover both trigger states, so the discrepancy between
-- the clean chain and the production probe cannot change behaviour either way.
--
-- Every assertion fails loudly. Run with ON_ERROR_STOP=1.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/58_signup_with_defaults_trigger.sql

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

-- ============================================================================
-- GROUP 1 — install the production trigger, and assert the precondition
-- ============================================================================
DO $g1$
DECLARE
  v_trigger int;
BEGIN
  -- The production definition, reproduced from the captured schema probe.
  CREATE OR REPLACE FUNCTION public.handle_new_user_defaults()
  RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
  SET search_path = 'pg_catalog', 'public', 'pg_temp' AS $fn$
  BEGIN
    INSERT INTO public.user_xp (user_id) VALUES (new.id) ON CONFLICT (user_id) DO NOTHING;
    INSERT INTO public.user_learning (user_id) VALUES (new.id) ON CONFLICT (user_id) DO NOTHING;
    RETURN new;
  END;
  $fn$;

  CREATE TRIGGER on_auth_user_created_defaults
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user_defaults();

  SELECT count(*) INTO v_trigger
    FROM pg_trigger t
   WHERE t.tgrelid = 'auth.users'::regclass
     AND t.tgname = 'on_auth_user_created_defaults'
     AND NOT t.tgisinternal;

  IF v_trigger <> 1 THEN
    RAISE EXCEPTION 'PRECONDITION FAIL: the production trigger was not installed, so this suite proves nothing';
  END IF;

  RAISE NOTICE 'ok: the production signup trigger is installed — testing the trigger-present state';
END
$g1$;

-- ============================================================================
-- GROUP 2 — signup completes, and the trigger pre-creates both rows
-- ============================================================================
DO $g2$
DECLARE
  v_uid    uuid := 'f6000000-0000-0000-0000-000000000001';
  v_biz    uuid;
  v_staff  uuid;
  v_org    uuid;
  v_role   text;
  v_active boolean;
  v_n      int;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_uid, 'defaults-signup@example.com');

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  SET LOCAL ROLE authenticated;
  SELECT p_business_id, p_staff_id INTO v_biz, v_staff
    FROM public.create_business_and_owner('Defaults Co');
  RESET ROLE;

  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: create_business_and_owner returned a NULL business id with the trigger present';
  END IF;
  IF v_staff IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: create_business_and_owner returned a NULL staff id with the trigger present';
  END IF;

  SELECT s.role, s.is_active, b.organization_id
    INTO v_role, v_active, v_org
    FROM public.staff s
    JOIN public.businesses b ON b.id = s.business_id
   WHERE s.user_id = v_uid;

  IF v_role IS DISTINCT FROM 'owner' THEN
    RAISE EXCEPTION 'TEST FAIL: founder role is %, expected owner', v_role;
  END IF;
  IF v_active IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: founder staff row is not active';
  END IF;
  IF v_org IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: business has no organization — onboarding incomplete';
  END IF;

  -- The trigger's documented effect: both per-user rows exist from signup.
  SELECT count(*) INTO v_n FROM public.user_xp WHERE user_id = v_uid;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: user_xp holds % rows after signup, expected the trigger to pre-create exactly 1', v_n;
  END IF;

  SELECT count(*) INTO v_n FROM public.user_learning WHERE user_id = v_uid;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: user_learning holds % rows after signup, expected the trigger to pre-create exactly 1', v_n;
  END IF;

  RAISE NOTICE 'ok: signup created business/staff/owner, and the trigger pre-created one row in each per-user table';
END
$g2$;

-- ============================================================================
-- GROUP 3 — XP award tolerates the pre-created row: updates it, never duplicates
-- ============================================================================
DO $g3$
DECLARE
  v_uid   uuid := 'f6000000-0000-0000-0000-000000000001';
  v_total int;
  v_level int;
  v_rows  int;
  v_rec   record;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  SET LOCAL ROLE authenticated;
  SELECT * INTO v_rec FROM public.award_xp_with_streak(v_uid, 10, 'defaults_probe', 'probe');
  RESET ROLE;

  SELECT count(*), max(xp_total), max(level) INTO v_rows, v_total, v_level
    FROM public.user_xp WHERE user_id = v_uid;

  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: user_xp holds % rows after the first award, expected 1 — the pre-created row was duplicated', v_rows;
  END IF;
  IF v_total IS DISTINCT FROM 10 THEN
    RAISE EXCEPTION 'TEST FAIL: after the first award xp_total is %, expected 10 — the pre-created row was not updated', v_total;
  END IF;
  IF v_level IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: level was not computed';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  SELECT * INTO v_rec FROM public.award_xp_with_streak(v_uid, 5, 'defaults_probe2', 'probe');
  RESET ROLE;

  SELECT count(*), max(xp_total) INTO v_rows, v_total FROM public.user_xp WHERE user_id = v_uid;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: user_xp holds % rows for one user, expected 1', v_rows;
  END IF;
  IF v_total IS DISTINCT FROM 15 THEN
    RAISE EXCEPTION 'TEST FAIL: after the second award xp_total is %, expected 15', v_total;
  END IF;

  RAISE NOTICE 'ok: XP awarded onto the trigger-pre-created row and accumulated to 15 on a single row';
END
$g3$;

-- ============================================================================
-- GROUP 4 — learning upsert and RPC update the pre-created row, on one row
-- ============================================================================
DO $g4$
DECLARE
  v_uid  uuid := 'f6000000-0000-0000-0000-000000000001';
  v_rows int;
  v_acc  int;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  INSERT INTO public.user_learning (user_id, learning_data, top_features, last_learning_at)
  VALUES (v_uid, '{"interactions":{"a":1}}'::jsonb, '[]'::jsonb, now())
  ON CONFLICT (user_id) DO UPDATE
    SET learning_data = EXCLUDED.learning_data,
        last_learning_at = EXCLUDED.last_learning_at;
  RESET ROLE;

  SELECT count(*) INTO v_rows FROM public.user_learning WHERE user_id = v_uid;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: user_learning holds % rows after upsert, expected 1 — the pre-created row was duplicated', v_rows;
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  PERFORM public.increment_user_learning(v_uid, 'suggestions_accepted');
  RESET ROLE;

  SELECT count(*), max(suggestions_accepted) INTO v_rows, v_acc
    FROM public.user_learning WHERE user_id = v_uid;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: increment_user_learning changed the row count to %', v_rows;
  END IF;
  IF v_acc IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: increment_user_learning did not update the pre-created row';
  END IF;

  RAISE NOTICE 'ok: learning upserted onto the trigger-pre-created row and updated by RPC on a single row';
END
$g4$;

-- ============================================================================
-- GROUP 5 — subsequent operations work, and the user reads only their own row
-- ============================================================================
DO $g5$
DECLARE
  v_uid   uuid := 'f6000000-0000-0000-0000-000000000001';
  v_other uuid := 'f6000000-0000-0000-0000-000000000002';
  v_seen  int;
  v_leak  int;
  v_staff uuid;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  PERFORM public.check_achievements(v_uid);
  RESET ROLE;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_seen FROM public.user_xp WHERE user_id = v_uid;
  RESET ROLE;

  IF v_seen <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: the owner sees % of their own user_xp rows, expected 1', v_seen;
  END IF;

  -- A second signup also gets its own pre-created row, and cannot see the first's.
  INSERT INTO auth.users (id, email) VALUES (v_other, 'defaults-signup-2@example.com');

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_other::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_leak FROM public.user_xp WHERE user_id = v_uid;
  RESET ROLE;

  IF v_leak <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: a second user can see % of the first user''s user_xp rows', v_leak;
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_other::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  SELECT p_staff_id INTO v_staff FROM public.create_business_and_owner('Defaults Two');
  RESET ROLE;

  IF v_staff IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: a second signup did not complete with the trigger present';
  END IF;

  RAISE NOTICE 'ok: achievements, own-row read, cross-user denial and a second signup all work with the trigger present';
END
$g5$;

-- ============================================================================
-- GROUP 6 — NEGATIVE CONTROL: dropping the trigger stops the pre-creation
-- ============================================================================
DO $g6$
DECLARE
  v_uid   uuid := 'f6000000-0000-0000-0000-000000000003';
  v_xp    int;
  v_learn int;
BEGIN
  DROP TRIGGER on_auth_user_created_defaults ON auth.users;

  INSERT INTO auth.users (id, email) VALUES (v_uid, 'defaults-control@example.com');

  SELECT count(*) INTO v_xp    FROM public.user_xp       WHERE user_id = v_uid;
  SELECT count(*) INTO v_learn FROM public.user_learning WHERE user_id = v_uid;

  IF v_xp <> 0 OR v_learn <> 0 THEN
    RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: rows were created with the trigger dropped (user_xp=%, user_learning=%), so GROUP 2 does not prove the trigger produced them', v_xp, v_learn;
  END IF;

  RAISE NOTICE 'ok: negative control — with the trigger dropped, signup pre-created no rows, so GROUP 2''s rows came from the trigger';
END
$g6$;

ROLLBACK;
