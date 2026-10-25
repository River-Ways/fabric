-- ============================================================================
-- 53 — signup, XP and learning initialization WITHOUT the production-only
--      `on_auth_user_created_defaults` trigger
-- ============================================================================
-- WHY THIS EXISTS
-- Production carries a trigger on auth.users that no migration defines:
--
--     on_auth_user_created_defaults -> public.handle_new_user_defaults()
--
-- whose body pre-creates two per-user rows (user_xp, user_learning). The release
-- candidate builds a database with no such trigger.
--
-- CORRECTION (2026-10-25): an earlier version of this header claimed converging
-- production "would remove it". That is wrong, and it was verified against the
-- plan: no migration in the reviewed apply set contains `DROP TRIGGER ... ON
-- auth.users`, and none defines handle_new_user_defaults, so applying the set
-- leaves the trigger in place. This suite therefore proves the trigger's absence
-- is *survivable* — the state of the clean chain, and of any environment that
-- never carried it — not that production will lack it.
--
-- The trigger-present state, which is what a converged production actually
-- keeps, is proven by companion suite 58_signup_with_defaults_trigger.sql. That
-- suite installs a faithful replica and shows signup and initialization tolerate
-- the two rows it pre-creates. The pair covers both states, so the discrepancy
-- between the clean chain and the production probe cannot change behaviour
-- either way.
--
-- This suite is written to fail if the trigger is load-bearing rather than
-- merely redundant. GROUP 1 asserts the trigger is absent: if a later migration
-- re-adds it, GROUP 1 fails and the rest of the reasoning is void.
--
-- The mechanism that makes the trigger redundant is a lazy-create path on both
-- tables, each reached by the operation that needs the row:
--
--   user_xp        GamificationContext.loadUserData() inserts when absent, and
--                  award_xp_with_streak() inserts `on conflict do nothing`.
--   user_learning  eventTracker.upsertLearningData() upserts on conflict(user_id),
--                  and the table carries UNIQUE (user_id).
--
-- Signup itself does not touch either table: it runs through
-- create_business_and_owner(), which writes organizations, businesses and staff.
--
-- GROUP 6 is the negative control. It creates a replica of the production
-- trigger inside this transaction, shows that GROUP 2's "no auto-created rows"
-- assertion then fails, and drops it. Without that control, GROUP 2 could pass
-- vacuously if the assertion were simply wrong.
--
-- Every assertion fails loudly. Run with ON_ERROR_STOP=1.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/53_signup_without_defaults_trigger.sql
-- ============================================================================

\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- GROUP 1 — the tested precondition: no signup trigger is present
-- ---------------------------------------------------------------------------
DO $g1$
DECLARE
  v_trigger int;
  v_function int;
BEGIN
  SELECT count(*) INTO v_trigger
    FROM pg_trigger
   WHERE tgrelid = 'auth.users'::regclass
     AND NOT tgisinternal;

  IF v_trigger <> 0 THEN
    RAISE EXCEPTION 'PRECONDITION FAIL: auth.users carries % trigger(s); this suite proves the retired state and is void while a trigger exists', v_trigger;
  END IF;

  SELECT count(*) INTO v_function
    FROM pg_proc
   WHERE proname = 'handle_new_user_defaults';

  IF v_function <> 0 THEN
    RAISE EXCEPTION 'PRECONDITION FAIL: handle_new_user_defaults() still exists; this suite proves the retired state';
  END IF;

  RAISE NOTICE 'ok: no trigger on auth.users and no handle_new_user_defaults() — testing the retired state';
END
$g1$;

-- ---------------------------------------------------------------------------
-- GROUP 2 — signup completes, and neither table is auto-populated
-- ---------------------------------------------------------------------------
DO $g2$
DECLARE
  v_uid     uuid := 'f5000000-0000-0000-0000-000000000001';
  v_biz     uuid;
  v_staff   uuid;
  v_org     uuid;
  v_role    text;
  v_active  boolean;
  v_n       int;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_uid, 'notrigger-signup@example.com');

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  -- Call as the app does: an authenticated session invoking the onboarding RPC.
  SET LOCAL ROLE authenticated;
  SELECT p_business_id, p_staff_id INTO v_biz, v_staff
    FROM public.create_business_and_owner('NoTrigger Co');
  RESET ROLE;

  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: create_business_and_owner returned a NULL business id';
  END IF;
  IF v_staff IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: create_business_and_owner returned a NULL staff id';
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
    RAISE EXCEPTION 'TEST FAIL: business has no organization — onboarding incomplete without the trigger';
  END IF;

  -- The heart of the proof: signup did NOT need the trigger to pre-create rows.
  SELECT count(*) INTO v_n FROM public.user_xp WHERE user_id = v_uid;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: user_xp row was auto-created (% rows) — a signup trigger is present, so this suite is not testing the retired state', v_n;
  END IF;

  SELECT count(*) INTO v_n FROM public.user_learning WHERE user_id = v_uid;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: user_learning row was auto-created (% rows) — a signup trigger is present', v_n;
  END IF;

  RAISE NOTICE 'ok: signup created business/staff/owner with no trigger, and neither table was pre-populated';
END
$g2$;

-- ---------------------------------------------------------------------------
-- GROUP 3 — XP initialization works lazily, and accumulates
-- ---------------------------------------------------------------------------
DO $g3$
DECLARE
  v_uid   uuid := 'f5000000-0000-0000-0000-000000000001';
  v_total int;
  v_level int;
  v_rows  int;
  v_rec   record;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);

  SET LOCAL ROLE authenticated;
  SELECT * INTO v_rec FROM public.award_xp_with_streak(v_uid, 10, 'notrigger_probe', 'probe');
  RESET ROLE;

  SELECT xp_total, level INTO v_total, v_level FROM public.user_xp WHERE user_id = v_uid;
  IF v_total IS DISTINCT FROM 10 THEN
    RAISE EXCEPTION 'TEST FAIL: after the first award xp_total is %, expected 10 — the lazy insert did not run', v_total;
  END IF;
  IF v_level IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: level was not computed';
  END IF;

  -- A second award must accumulate on the same row, not create a second one.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  SELECT * INTO v_rec FROM public.award_xp_with_streak(v_uid, 5, 'notrigger_probe2', 'probe');
  RESET ROLE;

  SELECT count(*), max(xp_total) INTO v_rows, v_total FROM public.user_xp WHERE user_id = v_uid;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: user_xp holds % rows for one user, expected 1', v_rows;
  END IF;
  IF v_total IS DISTINCT FROM 15 THEN
    RAISE EXCEPTION 'TEST FAIL: after the second award xp_total is %, expected 15', v_total;
  END IF;

  RAISE NOTICE 'ok: XP initialized lazily on first award and accumulated to 15 on a single row';
END
$g3$;

-- ---------------------------------------------------------------------------
-- GROUP 4 — learning initialization works lazily, on one row
-- ---------------------------------------------------------------------------
DO $g4$
DECLARE
  v_uid  uuid := 'f5000000-0000-0000-0000-000000000001';
  v_rows int;
  v_acc  int;
BEGIN
  -- The app path: an upsert keyed on user_id.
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
    RAISE EXCEPTION 'TEST FAIL: user_learning holds % rows after upsert, expected 1', v_rows;
  END IF;

  -- The RPC path.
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
    RAISE EXCEPTION 'TEST FAIL: increment_user_learning did not update the row';
  END IF;

  RAISE NOTICE 'ok: learning initialized lazily by upsert and updated by RPC on a single row';
END
$g4$;

-- ---------------------------------------------------------------------------
-- GROUP 5 — subsequent operations work, and the user reads only their own row
-- ---------------------------------------------------------------------------
DO $g5$
DECLARE
  v_uid    uuid := 'f5000000-0000-0000-0000-000000000001';
  v_other  uuid := 'f5000000-0000-0000-0000-000000000002';
  v_ach    int;
  v_seen   int;
  v_leak   int;
  v_staff  uuid;
BEGIN
  -- Achievement evaluation, which reads user_xp.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_ach FROM public.check_achievements(v_uid);
  RESET ROLE;

  -- The signed-in user can read their own XP.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_uid::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_seen FROM public.user_xp WHERE user_id = v_uid;
  RESET ROLE;
  IF v_seen <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: the owner sees % of their own user_xp rows, expected 1', v_seen;
  END IF;

  -- A second user must not see the first user's row (RLS still holds with no
  -- trigger involved in row creation).
  INSERT INTO auth.users (id, email) VALUES (v_other, 'notrigger-signup-2@example.com');
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_other::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_leak FROM public.user_xp WHERE user_id = v_uid;
  RESET ROLE;
  IF v_leak <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: a second user can see % of the first user''s user_xp rows', v_leak;
  END IF;

  -- A second signup must also work.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_other::text, 'role', 'authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  SELECT p_staff_id INTO v_staff FROM public.create_business_and_owner('NoTrigger Two');
  RESET ROLE;
  IF v_staff IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: a second signup failed without the trigger';
  END IF;

  RAISE NOTICE 'ok: achievements, own-row read, cross-user denial and a second signup all work with no trigger';
END
$g5$;

-- ---------------------------------------------------------------------------
-- GROUP 6 — NEGATIVE CONTROL: the GROUP 2 assertion actually detects the trigger
-- ---------------------------------------------------------------------------
-- Re-create a faithful replica of the production trigger inside this
-- transaction. If GROUP 2's "no auto-created rows" assertion is correct, it must
-- fire for a user created while the trigger exists. Then drop the replica; the
-- whole transaction rolls back regardless.
DO $g6$
DECLARE
  v_uid    uuid := 'f5000000-0000-0000-0000-000000000003';
  v_xp     int;
  v_learn  int;
  v_caught boolean := false;
BEGIN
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

  INSERT INTO auth.users (id, email) VALUES (v_uid, 'notrigger-control@example.com');

  SELECT count(*) INTO v_xp    FROM public.user_xp       WHERE user_id = v_uid;
  SELECT count(*) INTO v_learn FROM public.user_learning WHERE user_id = v_uid;

  IF v_xp = 0 AND v_learn = 0 THEN
    RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: the replica trigger created no rows, so the control proves nothing and GROUP 2 may be vacuous';
  END IF;

  -- The GROUP 2 shape, run against the trigger-present state: it must detect it.
  IF v_xp <> 0 THEN
    v_caught := true;
  END IF;
  IF NOT v_caught THEN
    RAISE EXCEPTION 'NEGATIVE CONTROL FAIL: GROUP 2''s assertion did not detect the replica trigger';
  END IF;

  DROP TRIGGER on_auth_user_created_defaults ON auth.users;
  DROP FUNCTION public.handle_new_user_defaults();

  RAISE NOTICE 'ok: negative control — the replica trigger pre-created user_xp=% and user_learning=%, and GROUP 2 detects exactly that', v_xp, v_learn;
END
$g6$;

ROLLBACK;
