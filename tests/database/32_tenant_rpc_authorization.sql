-- ============================================
-- Tenant RPC authorization closure
-- ============================================
-- Proves the missing membership guard is restored and the cross-tenant RPC
-- leaks it left behind are closed.
--
-- Defects under test:
--   1. `public.assert_business_access(uuid)` was referenced by 34 live functions
--      (and injected by 20260916193000_security_business_rpc_authorization_
--      hardening.sql) but never defined, so those functions fail at runtime and
--      the authorization injection no-opped.
--   2. SECURITY DEFINER RPCs that read or write tenant tables from a
--      caller-supplied id stayed authenticated-callable with no membership
--      check: cost_governor_compute_ledger, cost_governor_rollup,
--      assess_four_reality_discrepancy, run_report, reconcile_email_campaign,
--      verify_full_app_readiness, get_alert_actions.
--
-- Negative control: dropping `assert_business_access` makes GROUP 1 fail; running
-- the pre-fix bodies (or re-granting EXECUTE) makes GROUPs 2-4 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/32_tenant_rpc_authorization.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_call_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- call was NOT denied', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_call_ok(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE p_stmt;
  RAISE NOTICE 'ok (allowed): %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a1000000-0000-0000-0000-000000000001', 'owner-a@tnt.test'),
    ('a1000000-0000-0000-0000-000000000003', 'staff-a@tnt.test'),
    ('b1000000-0000-0000-0000-000000000002', 'owner-b@tnt.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('aaa10000-0000-0000-0000-000000000001', 'Org A Tnt'),
    ('bbb10000-0000-0000-0000-000000000001', 'Org B Tnt')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a1111111-1111-1111-1111-111111111111', 'Business A Tnt', 'aaa10000-0000-0000-0000-000000000001'),
    ('b1111111-1111-1111-1111-111111111111', 'Business B Tnt', 'bbb10000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a1000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-000000000001', 'Owner A', 'owner-a@tnt.test', 'owner', 'owner', true, true),
    ('a1000000-0000-0000-0000-000000000003', 'a1111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-000000000003', 'Staff A', 'staff-a@tnt.test', 'staff', 'staff', true, true),
    ('b1000000-0000-0000-0000-000000000002', 'b1111111-1111-1111-1111-111111111111', 'b1000000-0000-0000-0000-000000000002', 'Owner B', 'owner-b@tnt.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;

-- ---------------------------------------------------------------------------
-- GROUP 1: the membership guard exists and is enforced at the boundary.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('a1000000-0000-0000-0000-000000000003');
SELECT tests.assert_call_ok(
  'SELECT public.assert_business_access(''a1111111-1111-1111-1111-111111111111'')',
  'a member passes the membership guard for their own business');

SELECT tests.assert_call_denied(
  'SELECT public.assert_business_access(''b1111111-1111-1111-1111-111111111111'')',
  'a member of business A is refused business B by the guard');

SELECT tests.assert_call_denied(
  'SELECT public.assert_business_access(NULL)',
  'the guard refuses a NULL business id');

-- The 34 functions that call the helper must actually work now. Before the fix
-- each of these raised `function public.assert_business_access(uuid) does not
-- exist`, so reaching a normal result is itself the regression assertion.
SELECT tests.set_user('a1000000-0000-0000-0000-000000000001');
SELECT tests.assert_call_ok(
  'SELECT public.owner_intelligence(''a1111111-1111-1111-1111-111111111111'')',
  'owner_intelligence runs for the owning business (was: missing helper error)');

SELECT tests.assert_call_ok(
  'SELECT public.automation_health(''a1111111-1111-1111-1111-111111111111'')',
  'automation_health runs for the owning business (was: missing helper error)');

SELECT tests.assert_call_ok(
  'SELECT public.cost_governor(''a1111111-1111-1111-1111-111111111111'')',
  'cost_governor runs for the owning business (was: missing helper error)');

-- ---------------------------------------------------------------------------
-- GROUP 2: guarded RPCs refuse a business the caller does not belong to.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('a1000000-0000-0000-0000-000000000003');
SELECT tests.assert_call_denied(
  'SELECT public.cost_governor(''b1111111-1111-1111-1111-111111111111'')',
  'plain staff is refused cost_governor for another business');

SELECT tests.set_user('a1000000-0000-0000-0000-000000000001');
SELECT tests.assert_call_denied(
  'SELECT public.cost_governor(''b1111111-1111-1111-1111-111111111111'')',
  'owner A is refused cost_governor for business B');

-- ---------------------------------------------------------------------------
-- GROUP 3: internal-only RPCs are no longer authenticated-callable at all.
-- ---------------------------------------------------------------------------
-- Assert the privilege itself, not just that a call is refused: the injected
-- membership guard would also refuse these calls, so a call-denied check alone
-- cannot distinguish "revoked" from "guarded". Re-granting EXECUTE is what the
-- negative control does, and it must fail here.
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.cost_governor_compute_ledger(uuid,date)', 'EXECUTE'),
  'compute_ledger: authenticated has no EXECUTE (was: cross-tenant ledger write)');
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.cost_governor_rollup(uuid)', 'EXECUTE'),
  'rollup: authenticated has no EXECUTE (was: platform-wide usage rewrite)');
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.reconcile_email_campaign(uuid)', 'EXECUTE'),
  'reconcile_email_campaign: authenticated has no EXECUTE');
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.run_report(uuid)', 'EXECUTE'),
  'run_report: authenticated has no EXECUTE');
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.assess_four_reality_discrepancy(uuid)', 'EXECUTE'),
  'assess_four_reality_discrepancy: authenticated has no EXECUTE');
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.verify_full_app_readiness()', 'EXECUTE'),
  'verify_full_app_readiness: authenticated has no EXECUTE');

SELECT tests.set_user('a1000000-0000-0000-0000-000000000003');
SELECT tests.assert_call_denied(
  'SELECT public.cost_governor_compute_ledger(''b1111111-1111-1111-1111-111111111111'', NULL)',
  'compute_ledger cannot be called by an authenticated user');

SELECT tests.assert_call_denied(
  'SELECT public.cost_governor_rollup(NULL)',
  'rollup cannot be called by an authenticated user');

SELECT tests.assert_call_denied(
  'SELECT public.reconcile_email_campaign(''b1111111-1111-1111-1111-111111111111'')',
  'reconcile_email_campaign cannot be called by an authenticated user');

SELECT tests.assert_call_denied(
  'SELECT public.run_report(''b1111111-1111-1111-1111-111111111111'')',
  'run_report cannot be called by an authenticated user');

SELECT tests.assert_call_denied(
  'SELECT public.assess_four_reality_discrepancy(''b1111111-1111-1111-1111-111111111111'')',
  'assess_four_reality_discrepancy cannot be called by an authenticated user');

SELECT tests.assert_call_denied(
  'SELECT public.verify_full_app_readiness()',
  'verify_full_app_readiness cannot be called by an authenticated user');

-- ---------------------------------------------------------------------------
-- GROUP 4: get_alert_actions no longer bypasses RLS via definer rights.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT NOT prosecdef FROM pg_proc WHERE oid = to_regprocedure('public.get_alert_actions(uuid)')),
  'get_alert_actions runs as SECURITY INVOKER, so alert_action_map RLS applies');

-- ---------------------------------------------------------------------------
-- GROUP 5: the fix did not over-revoke. service_role retains the internal calls
-- that cron and the Edge Functions depend on.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  has_function_privilege('service_role', 'public.cost_governor_rollup(uuid)', 'EXECUTE'),
  'service_role can still run cost_governor_rollup for the scheduled rollup');
SELECT tests.assert_true(
  has_function_privilege('service_role', 'public.cost_governor_compute_ledger(uuid,date)', 'EXECUTE'),
  'service_role can still run cost_governor_compute_ledger');
SELECT tests.assert_true(
  has_function_privilege('service_role', 'public.reconcile_email_campaign(uuid)', 'EXECUTE'),
  'service_role can still run reconcile_email_campaign for the email Edge Functions');

RESET ROLE;

ROLLBACK;
