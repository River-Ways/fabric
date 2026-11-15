-- ============================================
-- Tenant RPC authorization closure
-- ============================================
-- Proves Simulation's direct-staff tenant guard, cross-tenant refusal, and
-- payroll normalization against the current staff_contracts model. The shared
-- assert_business_access helper is tested separately and is not redefined here.
--
-- Negative control: removing the guard or restoring unguarded RPC execution
-- makes the cross-tenant assertions fail.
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
    ('b1000000-0000-0000-0000-000000000002', 'owner-b@tnt.test'),
    ('c1000000-0000-0000-0000-000000000004', 'group-owner@tnt.test'),
    ('d1000000-0000-0000-0000-000000000005', 'group-member@tnt.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('aaa10000-0000-0000-0000-000000000001', 'Org A Tnt'),
    ('bbb10000-0000-0000-0000-000000000001', 'Org B Tnt')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a1111111-1111-1111-1111-111111111111', 'Business A Tnt', 'aaa10000-0000-0000-0000-000000000001'),
    ('b1111111-1111-1111-1111-111111111111', 'Business B Tnt', 'bbb10000-0000-0000-0000-000000000001'),
    ('c1111111-1111-1111-1111-111111111113', 'Business C Tnt', 'aaa10000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a1000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-000000000001', 'Owner A', 'owner-a@tnt.test', 'owner', 'owner', true, true),
    ('a1000000-0000-0000-0000-000000000003', 'a1111111-1111-1111-1111-111111111111', 'a1000000-0000-0000-0000-000000000003', 'Staff A', 'staff-a@tnt.test', 'staff', 'staff', true, true),
    ('b1000000-0000-0000-0000-000000000002', 'b1111111-1111-1111-1111-111111111111', 'b1000000-0000-0000-0000-000000000002', 'Owner B', 'owner-b@tnt.test', 'owner', 'owner', true, true),
    ('c1000000-0000-0000-0000-000000000004', 'a1111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000004', 'Group Owner', 'group-owner@tnt.test', 'staff', 'staff', true, true),
    ('d1000000-0000-0000-0000-000000000005', 'a1111111-1111-1111-1111-111111111111', 'd1000000-0000-0000-0000-000000000005', 'Group Member', 'group-member@tnt.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organization_memberships (organization_id, user_id, role, is_active) VALUES
    ('aaa10000-0000-0000-0000-000000000001', 'c1000000-0000-0000-0000-000000000004', 'group_owner', true),
    ('aaa10000-0000-0000-0000-000000000001', 'd1000000-0000-0000-0000-000000000005', 'group_member', true)
  ON CONFLICT DO NOTHING;

  INSERT INTO public.staff_contracts
    (staff_id, contract_type, start_date, salary_amount, salary_frequency, status)
  VALUES
    ('a1000000-0000-0000-0000-000000000001', 'permanent', CURRENT_DATE - 30, 120000, 'monthly', 'active'),
    ('c1000000-0000-0000-0000-000000000004', 'permanent', CURRENT_DATE - 30, 10000, 'weekly', 'active'),
    ('d1000000-0000-0000-0000-000000000005', 'permanent', CURRENT_DATE - 30, 5000, 'daily', 'active')
  ON CONFLICT DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;

-- ---------------------------------------------------------------------------
-- GROUP 1: the membership guard exists and is enforced at the boundary.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('a1000000-0000-0000-0000-000000000003');
SELECT tests.assert_call_ok(
  'SELECT public.assert_simulation_business_access(''a1111111-1111-1111-1111-111111111111'')',
  'a member passes the membership guard for their own business');

SELECT tests.assert_call_denied(
  'SELECT public.assert_business_access(''b1111111-1111-1111-1111-111111111111'')',
  'a member of business A is refused business B by the guard');

SELECT tests.assert_call_denied(
  'SELECT public.assert_business_access(NULL)',
  'the guard refuses a NULL business id');

-- Organization membership alone does not expand the shared direct-business guard.
SELECT tests.set_user('c1000000-0000-0000-0000-000000000004');
SELECT tests.assert_call_ok(
  'SELECT public.assert_business_access(''a1111111-1111-1111-1111-111111111111'')',
  'group owner can access a business where they also have direct staff membership');
SELECT tests.assert_call_denied(
  'SELECT public.assert_simulation_business_access(''c1111111-1111-1111-1111-111111111113'')',
  'group-owner role alone does not bypass the direct-business RPC guard');
SELECT tests.assert_call_denied(
  'SELECT public.run_simulation(''c1111111-1111-1111-1111-111111111113'', ''revenue_change'', ''{"delta_pct":5}''::jsonb)',
  'group-owner role alone does not authorize a sibling-business simulation');
SELECT tests.set_user('b1000000-0000-0000-0000-000000000002');
DO $no_contract_salary$
BEGIN
  BEGIN
    PERFORM public.run_simulation(
      'b1111111-1111-1111-1111-111111111111',
      'mass_hire',
      '{"count":1}'::jsonb
    );
    RAISE EXCEPTION 'TEST FAIL: mass_hire fabricated an average salary with no contracts';
  EXCEPTION
    WHEN invalid_parameter_value THEN
      RAISE NOTICE 'ok: mass_hire requires an explicit salary when no priced contracts exist';
  END;
END
$no_contract_salary$;
SELECT tests.set_user('a1000000-0000-0000-0000-000000000001');

SELECT tests.set_user('d1000000-0000-0000-0000-000000000005');
SELECT tests.assert_call_denied(
  'SELECT public.assert_simulation_business_access(''c1111111-1111-1111-1111-111111111113'')',
  'ordinary group member cannot access a sibling business');
SELECT tests.assert_call_denied(
  'SELECT public.run_simulation(''c1111111-1111-1111-1111-111111111113'', ''revenue_change'', ''{"delta_pct":5}''::jsonb)',
  'ordinary group member cannot simulate a sibling business');

SELECT tests.set_user('a1000000-0000-0000-0000-000000000001');
SELECT tests.assert_call_ok(
  'SELECT public.run_scenario_rehearsal(''a1111111-1111-1111-1111-111111111111'', ''headcount_change'', ''{}''::jsonb)',
  'business owner can run a tenant-scoped scenario rehearsal');
SELECT tests.assert_call_denied(
  'SELECT public.run_scenario_rehearsal(''b1111111-1111-1111-1111-111111111111'', ''headcount_change'', ''{}''::jsonb)',
  'business owner cannot rehearse another business');
SELECT tests.assert_call_ok(
  'SELECT public.run_simulation(''a1111111-1111-1111-1111-111111111111'', ''revenue_change'', ''{"delta_pct":10}''::jsonb)',
  'business owner can run a tenant-scoped simulation');
SELECT tests.assert_call_denied(
  'SELECT public.run_simulation(''b1111111-1111-1111-1111-111111111111'', ''revenue_change'', ''{"delta_pct":10}''::jsonb)',
  'business owner cannot simulate another business');

SELECT tests.assert_true(
  (SELECT monthly_payroll = 0 AND staff_with_salary = 0
   FROM public.internal_business_contract_payroll('b1111111-1111-1111-1111-111111111111'::uuid)),
  'invoker payroll helper returns no rows for another tenant under RLS'
);

DO $simulation_payroll$
DECLARE
  v_rehearsal jsonb;
  v_simulation jsonb;
  v_baseline numeric;
  v_raise_delta numeric;
  v_hire_delta numeric;
  v_projected_payroll numeric;
BEGIN
  v_rehearsal := public.run_scenario_rehearsal(
    'a1111111-1111-1111-1111-111111111111',
    'headcount_change',
    '{"headcount_change":1}'::jsonb
  );
  v_baseline := (v_rehearsal #>> '{baseline,monthly_payroll_minor}')::numeric;
  IF round(v_baseline, 2) <> 271666.67 THEN
    RAISE EXCEPTION 'contract payroll normalization mismatch: expected 271666.67, got %', v_baseline;
  END IF;
  v_projected_payroll := (v_rehearsal #>> '{projected,monthly_payroll_minor}')::numeric;
  IF round(v_projected_payroll, 2) <> 362222.22 THEN
    RAISE EXCEPTION 'contract-derived headcount salary mismatch: expected 362222.22, got %', v_projected_payroll;
  END IF;

  v_simulation := public.run_simulation(
    'a1111111-1111-1111-1111-111111111111',
    'salary_increase',
    '{"raise_pct":10,"staff_id":"a1000000-0000-0000-0000-000000000001"}'::jsonb
  );
  v_raise_delta := (v_simulation #>> '{monthly_payroll_impact,value}')::numeric;
  IF round(v_raise_delta, 2) <> 12000.00 THEN
    RAISE EXCEPTION 'monthly salary increase mismatch: expected 12000.00, got %', v_raise_delta;
  END IF;

  v_simulation := public.run_simulation(
    'a1111111-1111-1111-1111-111111111111',
    'mass_hire',
    '{"count":2}'::jsonb
  );
  v_hire_delta := (v_simulation #>> '{monthly_payroll_impact,value}')::numeric;
  IF round(v_hire_delta, 2) <> 181111.11 THEN
    RAISE EXCEPTION 'average contract salary normalization mismatch: expected 181111.11, got %', v_hire_delta;
  END IF;
END
$simulation_payroll$;

DO $simulation_acl$
BEGIN
  IF NOT has_function_privilege('authenticated', 'public.run_simulation(uuid,text,jsonb)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.run_scenario_rehearsal(uuid,text,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated Simulation RPC grants are missing';
  END IF;
  IF has_function_privilege('anon', 'public.run_simulation(uuid,text,jsonb)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.run_scenario_rehearsal(uuid,text,jsonb)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.assert_simulation_business_access(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute a tenant guard or Simulation RPC';
  END IF;
  IF NOT (SELECT prosecdef FROM pg_proc WHERE oid='public.run_simulation(uuid,text,jsonb)'::regprocedure)
     OR (SELECT prosecdef FROM pg_proc WHERE oid='public.run_scenario_rehearsal(uuid,text,jsonb)'::regprocedure) THEN
    RAISE EXCEPTION 'run_simulation must be guarded definer and run_scenario_rehearsal must remain invoker';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.internal_business_contract_payroll(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.internal_business_contract_payroll(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'contract payroll helper grants do not match RLS-scoped invoker use';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.assert_simulation_business_access(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.assert_simulation_business_access(uuid)', 'EXECUTE')
     OR NOT (SELECT prosecdef FROM pg_proc WHERE oid='public.assert_simulation_business_access(uuid)'::regprocedure) THEN
    RAISE EXCEPTION 'Simulation direct-staff guard grants or security mode are incorrect';
  END IF;
END
$simulation_acl$;

-- Existing tenant RPCs that call the helper must remain callable for the
-- owning business. Reaching a normal result is the regression assertion.
SELECT tests.set_user('a1000000-0000-0000-0000-000000000001');
SELECT tests.assert_call_ok(
  'SELECT public.owner_intelligence(''a1111111-1111-1111-1111-111111111111'')',
  'owner_intelligence runs for the owning business (tenant-scoped execution)');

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
