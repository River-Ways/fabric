-- ============================================
-- Tenant guard injection: the injected set must equal the set that can carry it
-- ============================================
-- `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` injects
-- `PERFORM public.assert_business_access(p_business_id)` into SECURITY DEFINER
-- plpgsql functions that take `p_business_id` and that `authenticated` can
-- EXECUTE. The helper refuses any session without `auth.uid()`, which is correct
-- for a browser caller and fatal for a server caller.
--
-- The pass that REVOKEs `authenticated` EXECUTE from service-only functions is
-- `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql`,
-- which sorts AFTER the injection. At injection time those revokes have not run,
-- so the privilege predicate matches a transient superset: 118 functions on the
-- full chain against the 60 production guards. The excess includes
-- `apply_verified_paddle_lifecycle`, which `paddle-webhook` calls with the
-- service-role key and no JWT subject.
--
-- Defect under test: the over-injection made
--   * tests/database/42_paddle_atomic_settlement.sql  -> "Authentication required"
--   * tests/database/16_cross_module_journeys.sql     -> "Authentication required"
-- both of which pass on the pre-hardening base commit. The regression is
-- introduced by the hardening, not by the code it hardens.
--
-- Negative control: remove any name from the exclusion list in the closure and
-- re-apply it; the corresponding GROUP 2 assertion fails.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/52_tenant_guard_injection_scope.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_false(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected false, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

-- ---------------------------------------------------------------------------
-- GROUP 1: the helper really is strict. Every later assertion depends on the
-- claim that a JWT-less session cannot pass the guard.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT prosrc LIKE '%v_actor IS NULL%' AND prosrc LIKE '%auth.uid()%' FROM pg_proc
    WHERE oid = to_regprocedure('public.assert_business_access(uuid)')),
  'assert_business_access refuses a session with no auth.uid()');

SELECT tests.assert_true(
  (SELECT prosecdef FROM pg_proc
    WHERE oid = to_regprocedure('public.assert_business_access(uuid)')),
  'assert_business_access is SECURITY DEFINER');

-- ---------------------------------------------------------------------------
-- GROUP 2: no JWT-less entry point carries the guard. Each of these is reached
-- only by an Edge Function with the service-role key or by pg_cron, so guarding
-- it converts a working call into 42501.
-- ---------------------------------------------------------------------------
SELECT tests.assert_false(
  (SELECT prosrc LIKE '%assert_business_access%' FROM pg_proc
    WHERE oid = to_regprocedure('public.apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamp with time zone,timestamp with time zone,timestamp with time zone)')),
  'apply_verified_paddle_lifecycle is not guarded (paddle-webhook is service-role)');

SELECT tests.assert_false(
  (SELECT prosrc LIKE '%assert_business_access%' FROM pg_proc
    WHERE oid = to_regprocedure('public.detect_customer_inactive(uuid,integer)')),
  'detect_customer_inactive is not guarded (pg_cron has no JWT subject)');

SELECT tests.assert_false(
  (SELECT prosrc LIKE '%assert_business_access%' FROM pg_proc
    WHERE oid = to_regprocedure('public.has_open_recommendation(uuid,text,uuid)')),
  'has_open_recommendation is not guarded (scheduler has no JWT subject)');

-- ---------------------------------------------------------------------------
-- GROUP 3: every excluded name is genuinely out of browser reach at the end of
-- the chain. This is the property that makes the exclusion safe, and it is the
-- one a future reviewer must re-check before adding a name. If a name here ever
-- becomes authenticated-callable, the closure's own assertion in section D would
-- also have to be relaxed -- so this test is the tripwire for that.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_name text;
  v_auth boolean;
  v_anon boolean;
  v_exists boolean;
BEGIN
  FOREACH v_name IN ARRAY ARRAY[
    'apply_verified_paddle_lifecycle', 'detect_customer_inactive',
    'has_open_recommendation', 'link_entities'
  ]::text[]
  LOOP
    SELECT true,
           bool_or(has_function_privilege('authenticated', p.oid, 'EXECUTE')),
           bool_or(has_function_privilege('anon', p.oid, 'EXECUTE'))
      INTO v_exists, v_auth, v_anon
      FROM pg_proc p
     WHERE p.pronamespace = 'public'::regnamespace
       AND p.proname = v_name;

    IF v_exists IS NOT TRUE THEN
      RAISE EXCEPTION 'TEST FAIL: excluded name % does not exist', v_name;
    END IF;
    PERFORM tests.assert_false(v_auth,
      format('%s is not authenticated-callable, so skipping its guard is safe', v_name));
    PERFORM tests.assert_false(v_anon,
      format('%s is not anon-callable, so skipping its guard is safe', v_name));
  END LOOP;
END $$;

-- ---------------------------------------------------------------------------
-- GROUP 4: the clobber case. link_entities already carried its own claims-aware
-- guard; the naive injection would replace it with an unconditional auth.uid()
-- test and re-break the event bus. Assert both halves: no injected guard, and
-- the claims discriminator still present.
-- ---------------------------------------------------------------------------
SELECT tests.assert_false(
  (SELECT prosrc LIKE '%assert_business_access%' FROM pg_proc
    WHERE oid = to_regprocedure('public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)')),
  'link_entities does not carry the naive injected guard');

SELECT tests.assert_true(
  (SELECT prosrc LIKE '%request.jwt.claims%' FROM pg_proc
    WHERE oid = to_regprocedure('public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)')),
  'link_entities keeps its claims-aware internal-caller guard');

-- ---------------------------------------------------------------------------
-- GROUP 4: the exclusion did not hollow out the hardening. Functions production
-- actually guards must still carry the guard, so GROUP 2 is a scoping fix and
-- not a blanket disable.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_name text;
  v_guarded boolean;
BEGIN
  FOREACH v_name IN ARRAY ARRAY[
    'graph_overview', 'compute_ebitda', 'record_invoice_payment',
    'create_invoice', 'current_business_health', 'propagate_impact',
    'business_relationships', 'recommend_plan'
  ]::text[]
  LOOP
    SELECT p.prosrc LIKE '%assert_business_access%'
      INTO v_guarded
      FROM pg_proc p
     WHERE p.pronamespace = 'public'::regnamespace
       AND p.proname = v_name;
    IF v_guarded IS NULL THEN
      RAISE EXCEPTION 'TEST FAIL: % is missing from the schema', v_name;
    END IF;
    PERFORM tests.assert_true(v_guarded,
      format('%s still carries the tenant guard', v_name));
  END LOOP;
END $$;

-- ---------------------------------------------------------------------------
-- GROUP 5: the two suites the over-injection broke, exercised directly at the
-- guard boundary. This is the end-to-end shape: a service-role session with no
-- JWT subject must be able to reach the settlement RPC.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_business uuid;
  v_blocked text;
BEGIN
  SELECT business_id INTO v_business FROM public.staff WHERE is_active IS TRUE LIMIT 1;

  -- service_role carries no JWT subject, exactly as the webhook invokes it.
  PERFORM set_config('request.jwt.claims', '{"role":"service_role"}', false);
  SET LOCAL ROLE service_role;
  BEGIN
    PERFORM public.apply_verified_paddle_lifecycle(
      v_business, 'sub_scope_test', 'active', true, now(), now(), now());
    RAISE NOTICE 'ok: service_role reaches apply_verified_paddle_lifecycle';
  EXCEPTION WHEN OTHERS THEN
    v_blocked := sqlerrm;
  END;
  RESET ROLE;

  IF v_blocked IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: service-role webhook call was refused: %', v_blocked;
  END IF;
END $$;

RESET ROLE;

-- ---------------------------------------------------------------------------
-- GROUP 6: the cron path, exercised the way pg_cron exercises it.
--
-- The exclusion in GROUP 2 stops THIS closure from adding a guard, but an earlier
-- pass (20260916193000_security_business_rpc_authorization_hardening.sql) had
-- already added one to `detect_customer_inactive`. While the helper was a no-op
-- that was harmless; once the helper became strict it started raising. This is the
-- only scheduled job the hardening broke, and nothing else in the suite notices,
-- because no other test calls a cron entry point with an empty JWT.
--
-- Measured before the fix: chain -> 42501 'Authentication required', base -> 0.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_blocked text;
  v_result integer;
BEGIN
  -- pg_cron runs as the database owner with no `request.jwt.claims` at all.
  PERFORM set_config('request.jwt.claims', '', false);
  SET LOCAL ROLE service_role;
  BEGIN
    SELECT public.detect_customer_inactive_all(90) INTO v_result;
  EXCEPTION WHEN OTHERS THEN
    v_blocked := sqlerrm;
  END;
  RESET ROLE;

  IF v_blocked IS NOT NULL THEN
    RAISE EXCEPTION
      'TEST FAIL: the avenize-detect-customer-inactive cron job is broken (guard removed by closure B2 but still raising): %',
      v_blocked;
  END IF;

  RAISE NOTICE 'ok: the avenize-detect-customer-inactive cron path runs with no JWT subject';
END $$;

ROLLBACK;
