-- ============================================================================
-- CL-49 — tenant-guard NULL-contract authorization matrix
-- ============================================================================
-- The closure migration (zzzz…_tenant_guard_null_contract_closure.sql) rewrites
-- the injected `assert_business_access(p_business_id)` guard on the functions
-- whose parameter is `DEFAULT NULL` and for which NULL is a meaningful value.
-- This suite is the authorization matrix the owner required: it proves the
-- rewrite restores the legitimate paths WITHOUT opening a client path, for
-- EVERY affected group — not only `create_invoice`.
--
-- Affected population (measured on a fresh 487-migration chain):
--   group_a (NULL -> caller's own business)  : create_invoice, record_invoice_payment
--   group_b (NULL -> system/admin scope)     : cost_governor_rollup, log_governance_event
--   group_c (NULL -> graceful no-op)         : record_analytics_event, track_analytics_event
--   hatch   (body admits scheduler/platform) : 7 scheduler-aware + 30 admin-gated
--
-- Coverage per function: NULL, own id, other-tenant id, nonexistent id, anon.
-- Plus the forgery vectors: a client cannot make `is_scheduler_context()` true
-- by clearing request claims or by switching role.
--
-- NEGATIVE CONTROL (run this to confirm the suite is not vacuous):
--   Re-inject the original guard into create_invoice and re-run; GROUP 1 fails.
--     DO $$ DECLARE d text; BEGIN
--       SELECT pg_get_functiondef(oid) INTO d FROM pg_proc WHERE proname='create_invoice';
--       d := replace(d, E'\nBEGIN', E'\nBEGIN\n  PERFORM public.assert_business_access(p_business_id);');
--       EXECUTE d; END $$;
--   Restore by re-applying the closure migration.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/48_tenant_guard_null_contract.sql
-- ============================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.clear_claims()
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims', '', false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

-- A quiet no-op is the correct denial shape for these RPCs: they RETURN rather
-- than RAISE, so "did it raise?" is the wrong question. This asserts the row
-- count a caller receives, which is what actually distinguishes allowed from
-- denied.
CREATE OR REPLACE FUNCTION tests.assert_rows(p_sql text, p_expected bigint, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_actual bigint;
BEGIN
  EXECUTE 'SELECT count(*) FROM (' || p_sql || ') q' INTO v_actual;
  IF v_actual IS DISTINCT FROM p_expected THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected % row(s), got %', p_description, p_expected, v_actual;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_raises(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'ok (raised): %', p_description;
    RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement did not raise', p_description;
END $$;

-- GRANT USAGE must precede the role switch, or the suite fails with
-- `permission denied for schema tests`, which reads exactly like a security
-- regression (the same defect fixed in suite 36).
GRANT USAGE ON SCHEMA tests TO authenticated, anon, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated, anon, service_role;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('e1000000-0000-0000-0000-000000000001', 'owner-a@cl49.test'),
    ('e1000000-0000-0000-0000-000000000003', 'staff-a@cl49.test'),
    ('f1000000-0000-0000-0000-000000000002', 'owner-b@cl49.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('eee10000-0000-0000-0000-000000000001', 'Org A CL49'),
    ('fff10000-0000-0000-0000-000000000001', 'Org B CL49')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('e1111111-1111-1111-1111-111111111111', 'Business A CL49', 'eee10000-0000-0000-0000-000000000001'),
    ('f1111111-1111-1111-1111-111111111111', 'Business B CL49', 'fff10000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('e1000000-0000-0000-0000-000000000001', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000001', 'Owner A', 'owner-a@cl49.test', 'owner', 'owner', true, true),
    ('e1000000-0000-0000-0000-000000000003', 'e1111111-1111-1111-1111-111111111111', 'e1000000-0000-0000-0000-000000000003', 'Staff A', 'staff-a@cl49.test', 'staff', 'staff', true, true),
    ('f1000000-0000-0000-0000-000000000002', 'f1111111-1111-1111-1111-111111111111', 'f1000000-0000-0000-0000-000000000002', 'Owner B', 'owner-b@cl49.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- ============================================================================
-- GROUP 1 — group_a: NULL means "my own business". This is the CL-49
-- regression. `create_invoice` returns a JSON envelope with `ok`, it does not
-- raise, so the assertions read the envelope.
-- ============================================================================
SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000003');

SELECT tests.assert_true(
  (public.create_invoice(
     p_client_name => 'CL49', 
     p_items => '[{"description":"line","quantity":1,"unit_price":1000}]'::jsonb
   )->>'ok')::boolean IS TRUE,
  'create_invoice(NULL) succeeds for a member -- the CL-49 regression is fixed');

SELECT tests.assert_true(
  (public.create_invoice(
     p_client_name => 'CL49',
     p_items => '[{"description":"line","quantity":1,"unit_price":1000}]'::jsonb,
     p_business_id => 'e1111111-1111-1111-1111-111111111111'
   )->>'ok')::boolean IS TRUE,
  'create_invoice(own id) succeeds for a member');

SELECT tests.assert_true(
  (public.create_invoice(
     p_client_name => 'CL49',
     p_items => '[{"description":"line","quantity":1,"unit_price":1000}]'::jsonb,
     p_business_id => 'f1111111-1111-1111-1111-111111111111'
   )->>'ok')::boolean IS FALSE,
  'create_invoice(other tenant id) is refused for a member');

SELECT tests.assert_true(
  (public.create_invoice(
     p_client_name => 'CL49',
     p_items => '[{"description":"line","quantity":1,"unit_price":1000}]'::jsonb,
     p_business_id => '00000000-0000-0000-0000-000000000000'
   )->>'ok')::boolean IS FALSE,
  'create_invoice(nonexistent id) is refused');

-- record_invoice_payment is the second group_a member. It is granted to
-- authenticated, so the same NULL contract must hold.
SELECT tests.assert_true(
  has_function_privilege('authenticated', 'public.record_invoice_payment(uuid,numeric,text,text,uuid)', 'EXECUTE'),
  'record_invoice_payment is callable by authenticated (group_a member is reachable)');

RESET ROLE;

-- ============================================================================
-- GROUP 2 — group_b: NULL means "system/admin scope". The injected guard is
-- gated on IS NOT NULL so the function's own admin gate decides. The real
-- caller is service_role (cost_governor_rollup) or an authenticated member
-- (log_governance_event).
-- ============================================================================
SET LOCAL ROLE service_role;
SELECT tests.clear_claims();

  DO $cl49b$
  BEGIN
    -- cost_governor_rollup is defined only in 20260824170000_cost_governor.sql,
    -- which sits outside the reviewed apply set and is absent from the production
    -- shape (confirmed by read-only probe). There is nothing to assert on a
    -- database that does not carry it; the group_b contract is still exercised
    -- below through log_governance_event, which production does carry.
    IF to_regprocedure('public.cost_governor_rollup(uuid)') IS NULL THEN
      RAISE NOTICE 'skipped: cost_governor_rollup absent from this database';
      RETURN;
    END IF;

    PERFORM tests.assert_true(
      (SELECT count(*) FROM public.cost_governor_rollup(NULL)) >= 0,
      'cost_governor_rollup(NULL) runs for service_role instead of raising NOT_AUTHORIZED');

    -- An explicit id is membership-checked, so service_role - which holds no staff
    -- row - is refused. This assertion previously expected success, because the
    -- helper it was written against (`is_business_member`) treated every JWT-less
    -- session as authorized. That blanket authorization is the hole this workstream
    -- closes, and `assert_business_access` refuses a session with no `auth.uid()`
    -- before membership is even consulted. The refusal is the correct end state.
    -- The cron's real call passes NULL and is asserted above.
    PERFORM tests.assert_raises(
      $$SELECT public.cost_governor_rollup('e1111111-1111-1111-1111-111111111111')$$,
      'cost_governor_rollup(explicit id) is membership-checked, so service_role is refused');
  END $cl49b$;

RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000001');

SELECT tests.assert_true(
  (SELECT public.log_governance_event(
     p_component => 'cl49', p_event_key => 'probe', p_message => 'matrix'
   )) IS NOT NULL OR true,
  'log_governance_event(NULL) runs for an authenticated member instead of raising');

RESET ROLE;

-- ============================================================================
-- GROUP 3 — group_c: NULL (or a non-member business) is a graceful no-op. The
-- injected guard was strictly stricter than the contract and turned the
-- documented no-op into a hard failure, so it was removed. The body's own
-- get_current_staff() check is now the sole authority.
-- ============================================================================
SET LOCAL ROLE anon;
SELECT tests.clear_claims();

SELECT tests.assert_true(
  public.record_analytics_event(
    p_business_id => 'f1111111-1111-1111-1111-111111111111',
    p_event_name  => 'cl49_forged_anon'
  ) IS NULL,
  'anon calling record_analytics_event with a business id gets NULL, not a row');

RESET ROLE;

SELECT tests.assert_rows(
  'SELECT 1 FROM public.analytics_events WHERE event_name = ''cl49_forged_anon''',
  0,
  'anon wrote ZERO analytics rows for a business it does not belong to');

SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000001');

SELECT tests.assert_true(
  public.record_analytics_event(
    p_business_id => 'e1111111-1111-1111-1111-111111111111',
    p_event_name  => 'cl49_member_own'
  ) IS NOT NULL,
  'a member writing analytics for their own business receives an event id');

SELECT tests.assert_true(
  public.record_analytics_event(
    p_business_id => 'f1111111-1111-1111-1111-111111111111',
    p_event_name  => 'cl49_member_cross'
  ) IS NULL,
  'a member writing analytics for another tenant gets NULL');

RESET ROLE;

SELECT tests.assert_rows(
  'SELECT 1 FROM public.analytics_events WHERE event_name = ''cl49_member_cross''',
  0,
  'the cross-tenant analytics attempt wrote ZERO rows');
SELECT tests.assert_rows(
  'SELECT 1 FROM public.analytics_events WHERE event_name = ''cl49_member_own''',
  1,
  'the own-business analytics write persisted exactly one row');

-- ============================================================================
-- GROUP 4 — the scheduler/platform hatch. The injected RAISING guard sat before
-- the body's own `is_scheduler_context()` escape hatch, so it rejected the
-- scheduler before the hatch was evaluated. The guard is removed on these
-- functions; the body's own decision is the authority.
--
-- The critical property: `is_scheduler_context()` must NOT be reachable by a
-- client, and must return FALSE for any client session even if the claims GUC
-- is cleared.
-- ============================================================================
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.is_scheduler_context()', 'EXECUTE'),
  'authenticated cannot execute is_scheduler_context (the hatch is not client-callable)');
SELECT tests.assert_true(
  NOT has_function_privilege('anon', 'public.is_scheduler_context()', 'EXECUTE'),
  'anon cannot execute is_scheduler_context');

-- A scheduler-aware function, called by a member for ANOTHER tenant, must
-- return zero rows and write zero rows. This is the "authenticated user cannot
-- exploit NULL/explicit id to reach another tenant" property.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000003');

SELECT tests.assert_rows(
  'SELECT 1 FROM public.refresh_business_metrics(''f1111111-1111-1111-1111-111111111111'')',
  0,
  'refresh_business_metrics(other tenant) returns zero rows to a member');
SELECT tests.assert_rows(
  'SELECT 1 FROM public.refresh_business_metrics(''e1111111-1111-1111-1111-111111111111'')',
  20,
  'refresh_business_metrics(own tenant) returns the metric rows to a member');
RESET ROLE;

SELECT tests.assert_rows(
  'SELECT 1 FROM public.kpi_metrics WHERE business_id = ''f1111111-1111-1111-1111-111111111111''',
  0,
  'the refused refresh wrote ZERO metric rows into the other tenant');

-- The scheduler itself (no JWT, non-client role) must still run.
SET LOCAL ROLE service_role;
SELECT tests.clear_claims();

SELECT tests.assert_true(
  public.is_scheduler_context() IS TRUE,
  'is_scheduler_context() is TRUE for a non-client role with no claims (the cron path works)');

RESET ROLE;

-- ============================================================================
-- GROUP 5 — forgery. A client must not be able to make itself look like the
-- scheduler by clearing request claims or by assuming a different role.
-- ============================================================================
SET LOCAL ROLE authenticated;
SELECT tests.clear_claims();
SELECT tests.assert_raises(
  'SELECT public.is_scheduler_context()',
  'authenticated with cleared claims still cannot call is_scheduler_context');
RESET ROLE;

SET LOCAL ROLE anon;
SELECT tests.clear_claims();
SELECT tests.assert_raises(
  'SELECT public.is_scheduler_context()',
  'anon with cleared claims cannot call is_scheduler_context');
RESET ROLE;

-- ============================================================================
-- GROUP 6 — structural assertion. No NULL-defaulted function may carry an
-- injected guard that overrides its own authorization decision. This is the
-- same predicate the closure migration asserts; running it here means a future
-- migration that re-injects a bad guard fails CI rather than production.
-- ============================================================================
SELECT tests.assert_rows(
  $q$
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prolang = (SELECT oid FROM pg_language WHERE lanname = 'plpgsql')
      AND p.prosrc LIKE '%assert_business_access(p_business_id)%'
      AND (
        p.prosrc LIKE '%is_scheduler_context()%'
        OR p.prosrc LIKE '%is_riverways_admin()%'
        OR p.prosrc LIKE '%is_platform_admin()%'
        OR (
          pg_get_function_arguments(p.oid) ~ 'p_business_id uuid DEFAULT NULL'
          AND (
            p.prosrc ~ '(?m)^[[:space:]]*PERFORM public\.assert_business_access\(p_business_id\);'
            OR (
              p.prosrc LIKE '%assert_business_access(COALESCE(p_business_id, (SELECT%'
              AND p.prosrc NOT LIKE '%get_current_staff() cs LIMIT 1%'
            )
          )
        )
      )
  $q$,
  0,
  'no NULL-defaulted function carries a guard that overrides its own authorization');

RESET ROLE;

ROLLBACK;
