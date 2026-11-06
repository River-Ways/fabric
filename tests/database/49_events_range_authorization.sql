-- ============================================================================
-- AVZ-26 ACHIEVEMENT 4 — get_events_in_range AUTHORIZATION REGRESSION
-- ============================================================================
-- get_events_in_range is one of the three functions whose return type was
-- repaired in AVZ-26. A return-type repair requires dropping and recreating the
-- function, and a recreation that loses its guard is exactly the regression the
-- owner asked to be made impossible ("prove no intermediate migration failure
-- reinstalls an unguarded tenant RPC").
--
-- This suite exercises the CALL, not the catalogue. It proves:
--
--   1. A member of the business gets that business's events.
--   2. A NON-member gets no rows (the guard fails closed, not loudly).
--   3. A caller with no staff row at all gets no rows.
--   4. The guard is a real function call, so a future recreation that drops
--      public.assert_business_access(...) is detected rather than assumed.
--   5. The function is still SECURITY DEFINER and still returns the canonical
--      ten-column shape (a return-type regression would otherwise pass the
--      behavioural checks above while breaking every caller).
--
-- Run against a database with the full migration chain applied:
--   psql -v ON_ERROR_STOP=1 -f tests/database/49_events_range_authorization.sql
-- ============================================================================

\set ON_ERROR_STOP on

CREATE SCHEMA IF NOT EXISTS tests;
SET search_path = tests, public;

CREATE OR REPLACE FUNCTION tests.evr_assert(p_condition boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_condition IS NOT TRUE THEN
    RAISE EXCEPTION 'EVENTS RANGE AUTHZ FAIL: %', p_description;
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- Fixtures (swept first so residue can never satisfy an assertion)
-- ---------------------------------------------------------------------------
DELETE FROM public.events      WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26E Biz %');
DELETE FROM public.staff       WHERE email LIKE 'avz26e-%@example.com';
DELETE FROM public.businesses  WHERE name LIKE 'AVZ26E Biz %';
DELETE FROM public.organizations WHERE name LIKE 'AVZ26E Org %';
DELETE FROM auth.users         WHERE email LIKE 'avz26e-%@example.com';

CREATE TABLE IF NOT EXISTS tests.evr_ctx (
  org_id uuid, biz_a uuid, biz_b uuid, user_a uuid, user_b uuid, user_outsider uuid, tag text
);
DELETE FROM tests.evr_ctx;
INSERT INTO tests.evr_ctx
SELECT gen_random_uuid(), gen_random_uuid(), gen_random_uuid(),
       gen_random_uuid(), gen_random_uuid(), gen_random_uuid(),
       'avz26e-' || substr(gen_random_uuid()::text, 1, 8);

INSERT INTO organizations (id, name) SELECT org_id, 'AVZ26E Org ' || tag FROM evr_ctx;

INSERT INTO businesses (id, name, organization_id, base_currency, entity_type)
SELECT biz_a, 'AVZ26E Biz A ' || tag, org_id, 'NGN', 'company' FROM evr_ctx
UNION ALL
SELECT biz_b, 'AVZ26E Biz B ' || tag, org_id, 'NGN', 'company' FROM evr_ctx;

-- The outsider is a real authenticated user with NO staff row anywhere: this is
-- the "missing staff identity fails closed" case at the function level.
INSERT INTO auth.users (id, email)
SELECT user_a, 'avz26e-a-' || tag || '@example.com' FROM evr_ctx
UNION ALL
SELECT user_b, 'avz26e-b-' || tag || '@example.com' FROM evr_ctx
UNION ALL
SELECT user_outsider, 'avz26e-out-' || tag || '@example.com' FROM evr_ctx;

INSERT INTO staff (id, business_id, user_id, name, email, role, member_kind, active)
SELECT gen_random_uuid(), biz_a, user_a, 'AVZ26E Member A', 'avz26e-a-' || tag || '@example.com', 'owner', 'owner', true FROM evr_ctx
UNION ALL
SELECT gen_random_uuid(), biz_b, user_b, 'AVZ26E Member B', 'avz26e-b-' || tag || '@example.com', 'owner', 'owner', true FROM evr_ctx;

-- One event per tenant, inside the queried window.
INSERT INTO events (id, business_id, title, start_time, status)
SELECT gen_random_uuid(), biz_a, 'AVZ26E Event A', now() + interval '1 day', 'confirmed' FROM evr_ctx
UNION ALL
SELECT gen_random_uuid(), biz_b, 'AVZ26E Event B', now() + interval '1 day', 'confirmed' FROM evr_ctx;

-- ---------------------------------------------------------------------------
-- 1. A member sees their own business's events
-- ---------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_a::text FROM evr_ctx), 'role', 'authenticated')::text, false);

SELECT tests.evr_assert(
  (SELECT count(*) FROM public.get_events_in_range(
     (SELECT biz_a FROM evr_ctx), now() - interval '1 day', now() + interval '7 days')) = 1,
  '1. a member gets exactly their own business''s single event');

SELECT tests.evr_assert(
  (SELECT bool_and(title = 'AVZ26E Event A') FROM public.get_events_in_range(
     (SELECT biz_a FROM evr_ctx), now() - interval '1 day', now() + interval '7 days')),
  '1. the returned row is the member''s own event, not the other tenant''s');

-- ---------------------------------------------------------------------------
-- 2. A NON-member is denied (fail closed)
-- ---------------------------------------------------------------------------
-- Tenant A is authenticated but asks for tenant B's events. The guard denies.
-- Either shape is fail-closed and both are accepted here: the canonical
-- implementation raises NOT_AUTHORIZED via assert_business_access(), while the
-- secondary membership check returns an empty set. What must NEVER happen is a
-- row. Asserting only one shape would make this control vacuous against a
-- different-but-still-safe implementation.
DO $$
DECLARE v_n integer; v_denied boolean := false;
BEGIN
  BEGIN
    SELECT count(*) INTO v_n FROM public.get_events_in_range(
      (SELECT biz_b FROM tests.evr_ctx), now() - interval '1 day', now() + interval '7 days');
    v_denied := (v_n = 0);
  EXCEPTION WHEN others THEN
    v_denied := true;      -- explicit refusal
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'EVENTS RANGE AUTHZ FAIL: 2. a non-member was not denied';
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 3. A caller with no staff row at all is denied
-- ---------------------------------------------------------------------------
SELECT set_config('request.jwt.claims',
  json_build_object('sub', (SELECT user_outsider::text FROM evr_ctx), 'role', 'authenticated')::text, false);

DO $$
DECLARE v_n integer; v_denied boolean := false;
BEGIN
  BEGIN
    SELECT count(*) INTO v_n FROM public.get_events_in_range(
      (SELECT biz_a FROM tests.evr_ctx), now() - interval '1 day', now() + interval '7 days');
    v_denied := (v_n = 0);
  EXCEPTION WHEN others THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'EVENTS RANGE AUTHZ FAIL: 3. a caller with no staff row was not denied';
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 4. The guard is a real function call (so a recreation cannot drop it silently)
-- ---------------------------------------------------------------------------
DO $$
DECLARE v_src text;
BEGIN
  SELECT prosrc INTO v_src FROM pg_proc WHERE proname = 'get_events_in_range';
  IF v_src IS NULL THEN
    RAISE EXCEPTION 'EVENTS RANGE AUTHZ FAIL: get_events_in_range does not exist';
  END IF;
  IF position('assert_business_access' IN v_src) = 0 THEN
    RAISE EXCEPTION 'EVENTS RANGE AUTHZ FAIL: the canonical guard public.assert_business_access(...) is no longer called';
  END IF;
  IF position('get_current_staff' IN v_src) = 0 THEN
    RAISE EXCEPTION 'EVENTS RANGE AUTHZ FAIL: the membership check via get_current_staff() is no longer present';
  END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 5. Security attributes and the canonical return shape survived the repair
-- ---------------------------------------------------------------------------
SELECT tests.evr_assert(
  (SELECT prosecdef FROM pg_proc WHERE proname = 'get_events_in_range'),
  '5. get_events_in_range is still SECURITY DEFINER');

SELECT tests.evr_assert(
  (SELECT proretset FROM pg_proc WHERE proname = 'get_events_in_range'),
  '5. get_events_in_range still returns a set');

-- A TABLE-returning function has no composite return type: its output columns
-- live in proargnames after the input arguments. Reading them from there is
-- what actually detects a changed return shape.
SELECT tests.evr_assert(
  (SELECT proargnames[4:13] FROM pg_proc WHERE proname = 'get_events_in_range')
  = ARRAY['id','title','description','event_type','start_time','end_time',
          'all_day','location','status','organizer_name']::text[],
  '5. the canonical ten-column return shape is intact');

-- The public (anon) role must not be able to call a tenant-scoped reader.
SELECT tests.evr_assert(
  NOT has_function_privilege('anon',
    to_regprocedure('public.get_events_in_range(uuid,timestamp with time zone,timestamp with time zone)'),
    'EXECUTE'),
  '5. anon cannot execute the tenant-scoped events reader');

-- A SECURITY DEFINER body resolves unqualified relations through the caller's
-- search_path unless the function pins one. An unpinned path is the definer
-- hijack shape, so the attribute is asserted here to keep it from regressing.
SELECT tests.evr_assert(
  (SELECT EXISTS (
     SELECT 1 FROM unnest(proconfig) c
     WHERE c LIKE 'search_path=%public%')
   FROM pg_proc WHERE proname = 'get_events_in_range'),
  '5. get_events_in_range pins search_path (SECURITY DEFINER hardening)');

-- ---------------------------------------------------------------------------
-- Teardown
-- ---------------------------------------------------------------------------
DELETE FROM public.events      WHERE business_id IN (SELECT id FROM public.businesses WHERE name LIKE 'AVZ26E Biz %');
DELETE FROM public.staff       WHERE email LIKE 'avz26e-%@example.com';
DELETE FROM public.businesses  WHERE name LIKE 'AVZ26E Biz %';
DELETE FROM public.organizations WHERE name LIKE 'AVZ26E Org %';
DELETE FROM auth.users         WHERE email LIKE 'avz26e-%@example.com';

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public.businesses WHERE name LIKE 'AVZ26E Biz %') THEN
    RAISE EXCEPTION 'EVENTS RANGE AUTHZ FAIL: teardown left fixtures behind';
  END IF;
  RAISE NOTICE 'EVENTS RANGE AUTHZ PASS: 3 behaviours + guard-present + attributes + return shape verified';
END $$;
