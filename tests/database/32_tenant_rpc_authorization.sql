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

-- Exercise the private service-owned helper via an isolated SECURITY DEFINER
-- test adapter. Live production has *no direct authenticated EXECUTE* on the
-- membership helper, so the regression must not weaken that boundary merely
-- to test its behavior. The adapter is rolled back with this test transaction.
CREATE OR REPLACE FUNCTION tests.call_business_access_as_definer(p_business_id uuid)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  PERFORM public.assert_business_access(p_business_id);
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
  'SELECT tests.call_business_access_as_definer(''a1111111-1111-1111-1111-111111111111'')',
  'a member passes the membership guard for their own business');

SELECT tests.assert_call_denied(
  'SELECT tests.call_business_access_as_definer(''b1111111-1111-1111-1111-111111111111'')',
  'a member of business A is refused business B by the guard');

SELECT tests.assert_call_denied(
  'SELECT tests.call_business_access_as_definer(NULL)',
  'the guard refuses a NULL business id');

-- Compare current least-privilege grants with the live production baseline.
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.assert_business_access(uuid)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.assert_business_access(uuid)', 'EXECUTE'),
  'direct client execution of assert_business_access remains revoked');
SELECT tests.assert_true(
  (SELECT prosecdef FROM pg_proc WHERE oid=to_regprocedure('public.assert_business_access(uuid)')),
  'membership guard retains SECURITY DEFINER execution for privileged callers');

-- No JWT subject is NOT an implicit service principal; the helper must deny.
SELECT set_config('request.jwt.claims', '{}'::text, false);
SELECT tests.assert_call_denied(
  'SELECT tests.call_business_access_as_definer(''a1111111-1111-1111-1111-111111111111'')',
  'missing JWT subject is denied, not trusted as a cron/service identity');
SELECT tests.set_user('a1000000-0000-0000-0000-000000000003');

-- Temporarily deactivate this fixture member under the privileged test
-- setup role, and verify active=false is DENIED despite valid JWT/membership.
-- Restore fixture state before the remaining suite; outer ROLLBACK preserves DB.
RESET ROLE;
UPDATE public.staff SET is_active = false
 WHERE user_id = 'a1000000-0000-0000-0000-000000000003'::uuid
   AND business_id = 'a1111111-1111-1111-1111-111111111111'::uuid;
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a1000000-0000-0000-0000-000000000003');
SELECT tests.assert_call_denied(
  'SELECT tests.call_business_access_as_definer(''a1111111-1111-1111-1111-111111111111'')',
  'inactive staff cannot access own business despite valid JWT');
RESET ROLE;
UPDATE public.staff SET is_active = true
 WHERE user_id = 'a1000000-0000-0000-0000-000000000003'::uuid
   AND business_id = 'a1111111-1111-1111-1111-111111111111'::uuid;
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a1000000-0000-0000-0000-000000000003');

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
-- GROUP 3b: the 8 SQL-language SECURITY DEFINER RPCs found at the
-- production-shaped intermediate apply must not become client-callable.
-- They were all inaccessible to authenticated in live production.
-- ---------------------------------------------------------------------------
DO $strict_sql_rpcs$
DECLARE
  sig text;
BEGIN
  FOREACH sig IN ARRAY ARRAY[
    'public.company_tree(uuid,uuid)',
    'public.has_open_recommendation(uuid,text,uuid)',
    'public.intelligence_capacity(uuid)',
    'public.intelligence_process_bottlenecks(uuid)',
    'public.intelligence_risk_anomalies(uuid)',
    'public.recommendation_effectiveness(uuid)',
    'public.recursive_neighbors(uuid,text,uuid,integer)',
    'public.resolve_canonical(uuid,text)'
  ] LOOP
    IF to_regprocedure(sig) IS NOT NULL AND (
      has_function_privilege('authenticated',to_regprocedure(sig),'EXECUTE')
      OR has_function_privilege('anon',to_regprocedure(sig),'EXECUTE')
    ) THEN
      RAISE EXCEPTION 'TEST FAIL: unguarded SQL tenant RPC became client-callable: %', sig;
    END IF;
  END LOOP;
END $strict_sql_rpcs$;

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
