-- Regression coverage for payroll line calculation and controlled state transitions.
-- Run after the full migration chain:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/48_payroll_controlled_workflow.sql

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text,
    true
  );
$$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.set_user(uuid) TO authenticated;

INSERT INTO auth.users (id, email) VALUES
  ('a8000000-0000-0000-0000-000000000001', 'payroll-owner-a@tenant.test'),
  ('a8000000-0000-0000-0000-000000000002', 'payroll-staff-a@tenant.test'),
  ('a8000000-0000-0000-0000-000000000004', 'payroll-manager-a@tenant.test'),
  ('a8000000-0000-0000-0000-000000000003', 'payroll-owner-b@tenant.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('a8001000-0000-0000-0000-000000000001', 'Payroll tenant A'),
  ('a8001000-0000-0000-0000-000000000002', 'Payroll tenant B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('a8002000-0000-0000-0000-000000000001', 'Payroll business A', 'a8001000-0000-0000-0000-000000000001'),
  ('a8002000-0000-0000-0000-000000000002', 'Payroll business B', 'a8001000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, member_kind, is_active, active
) VALUES
  -- Same identity is lower-privilege staff in B; payroll RPCs must resolve
  -- the role from the business that owns the target run, not an arbitrary row.
  ('a8000000-0000-0000-0000-000000000005', 'a8002000-0000-0000-0000-000000000002', 'a8000000-0000-0000-0000-000000000001', 'Owner A Staff B', 'Owner A Staff B', 'payroll-owner-a-b@tenant.test', 'staff', 'staff', true, true),
  ('a8000000-0000-0000-0000-000000000001', 'a8002000-0000-0000-0000-000000000001', 'a8000000-0000-0000-0000-000000000001', 'Owner A', 'Owner A', 'payroll-owner-a@tenant.test', 'owner', 'owner', true, true),
  ('a8000000-0000-0000-0000-000000000002', 'a8002000-0000-0000-0000-000000000001', 'a8000000-0000-0000-0000-000000000002', 'Staff A', 'Staff A', 'payroll-staff-a@tenant.test', 'staff', 'staff', true, true),
  ('a8000000-0000-0000-0000-000000000004', 'a8002000-0000-0000-0000-000000000001', 'a8000000-0000-0000-0000-000000000004', 'Manager A', 'Manager A', 'payroll-manager-a@tenant.test', 'manager', 'staff', true, true),
  ('a8000000-0000-0000-0000-000000000003', 'a8002000-0000-0000-0000-000000000002', 'a8000000-0000-0000-0000-000000000003', 'Owner B', 'Owner B', 'payroll-owner-b@tenant.test', 'owner', 'owner', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_runs (
  id, business_id, period_start, period_end, status, created_by
) VALUES (
  'a8003000-0000-0000-0000-000000000001',
  'a8002000-0000-0000-0000-000000000001',
  DATE '2026-10-01', DATE '2026-10-31', 'draft',
  'a8000000-0000-0000-0000-000000000001'
)
ON CONFLICT (id) DO NOTHING;

-- This identity is staff in business B as well as owner in A. Its B payslip
-- must never appear when the active payroll workspace is A.
INSERT INTO public.payroll_runs (
  id, business_id, period_start, period_end, status, created_by,
  total_gross, total_deductions, total_net, paid_at, paid_by, payment_reference
) VALUES (
  'a8003000-0000-0000-0000-000000000002',
  'a8002000-0000-0000-0000-000000000002',
  DATE '2026-10-01', DATE '2026-10-31', 'paid',
  'a8000000-0000-0000-0000-000000000005',
  123000, 0, 123000, NOW(),
  'a8000000-0000-0000-0000-000000000003', 'BANK-REF-TENANT-B'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_items (
  payroll_run_id, staff_id, basic_salary, allowances, overtime, bonuses,
  gross_salary, pension, paye, nhf, nsitf, other_deductions,
  total_deductions, net_salary
) VALUES (
  'a8003000-0000-0000-0000-000000000002',
  'a8000000-0000-0000-0000-000000000005',
  123000, 0, 0, 0, 123000, 0, 0, 0, 0, 0, 0, 123000
)
ON CONFLICT DO NOTHING;

SET LOCAL ROLE authenticated;

DO $payslip_contract$
BEGIN
  IF to_regprocedure('public.get_my_paid_payslips()') IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: cross-business zero-argument payslip RPC remains available';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.get_my_paid_payslips(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: active-business payslip RPC is not executable by authenticated users';
  END IF;
END
$payslip_contract$;

SELECT tests.set_user('a8000000-0000-0000-0000-000000000001');

DO $test$
DECLARE
  v_item_id uuid;
  v_run public.payroll_runs%ROWTYPE;
  v_denied boolean := false;
  v_invalid boolean := false;
BEGIN
  -- Managers have payroll.view: they can read run-level totals, but not
  -- employee-level salary lines or perform payroll mutations.
  PERFORM tests.set_user('a8000000-0000-0000-0000-000000000004');

  IF NOT EXISTS (SELECT 1 FROM public.payroll_runs WHERE id = 'a8003000-0000-0000-0000-000000000001') THEN
    RAISE EXCEPTION 'FAIL: manager cannot read permitted payroll run summary';
  END IF;
  RAISE NOTICE 'PASS: manager can read run-level payroll summary';

  BEGIN
    INSERT INTO public.payroll_runs (business_id, period_start, period_end, status, created_by)
    VALUES ('a8002000-0000-0000-0000-000000000001', DATE '2026-11-01', DATE '2026-11-30', 'draft', 'a8000000-0000-0000-0000-000000000004');
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: manager was allowed to create a payroll run'; END IF;
  RAISE NOTICE 'PASS: manager cannot create payroll runs';

  v_denied := false;
  BEGIN
    INSERT INTO public.payroll_items (
      payroll_run_id, staff_id, basic_salary, allowances, overtime, bonuses,
      gross_salary, pension, paye, nhf, nsitf, other_deductions,
      total_deductions, net_salary
    ) VALUES (
      'a8003000-0000-0000-0000-000000000001',
      'a8000000-0000-0000-0000-000000000002',
      100000, 0, 0, 0, 100000, 0, 0, 0, 0, 0, 0, 100000
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: manager was allowed to write payroll_items directly'; END IF;
  RAISE NOTICE 'PASS: direct payroll item writes are revoked';

  v_denied := false;
  BEGIN
    PERFORM public.add_payroll_item(
      'a8003000-0000-0000-0000-000000000001',
      'a8000000-0000-0000-0000-000000000002',
      100000, 0, 0, 0, 0, 0, 0, 0, 0
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: manager was allowed to add payroll items'; END IF;
  RAISE NOTICE 'PASS: manager cannot manage payroll';

  v_denied := false;
  BEGIN
    PERFORM public.transition_payroll_run('a8003000-0000-0000-0000-000000000001', 'calculate', null);
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: manager was allowed to transition payroll'; END IF;
  RAISE NOTICE 'PASS: manager cannot transition payroll';

  PERFORM tests.set_user('a8000000-0000-0000-0000-000000000001');
  v_item_id := public.add_payroll_item(
    'a8003000-0000-0000-0000-000000000001',
    'a8000000-0000-0000-0000-000000000002',
    300000, 50000, 10000, 5000, 24000, 18000, 7500, 0, 5000
  );

  PERFORM tests.set_user('a8000000-0000-0000-0000-000000000004');
  IF EXISTS (SELECT 1 FROM public.payroll_items WHERE payroll_run_id = 'a8003000-0000-0000-0000-000000000001') THEN
    RAISE EXCEPTION 'FAIL: manager can read confidential payroll items';
  END IF;
  RAISE NOTICE 'PASS: manager cannot read payroll items';
  PERFORM tests.set_user('a8000000-0000-0000-0000-000000000001');

  BEGIN
    PERFORM public.add_payroll_item(
      'a8003000-0000-0000-0000-000000000001',
      'a8000000-0000-0000-0000-000000000002',
      300000, 0, 0, 0, 0, 0, 0, 0, 0
    );
  EXCEPTION WHEN unique_violation THEN
    v_invalid := true;
  END;
  IF NOT v_invalid THEN RAISE EXCEPTION 'FAIL: duplicate employee payroll line was accepted'; END IF;
  RAISE NOTICE 'PASS: duplicate employee line is refused';

  v_denied := false;
  BEGIN
    PERFORM public.add_payroll_item(
      'a8003000-0000-0000-0000-000000000001',
      'a8000000-0000-0000-0000-000000000003',
      100000, 0, 0, 0, 0, 0, 0, 0, 0
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: cross-tenant employee was added to payroll'; END IF;
  RAISE NOTICE 'PASS: cross-tenant employee assignment is denied';

  PERFORM public.transition_payroll_run('a8003000-0000-0000-0000-000000000001', 'calculate', null);
  SELECT * INTO v_run FROM public.payroll_runs WHERE id = 'a8003000-0000-0000-0000-000000000001';
  IF v_run.status <> 'calculated'
     OR v_run.total_gross <> 365000
     OR v_run.total_deductions <> 54500
     OR v_run.total_net <> 310500 THEN
    RAISE EXCEPTION 'FAIL: payroll totals were not recomputed from line items';
  END IF;
  RAISE NOTICE 'PASS: payroll totals are calculated from stored line items';

  PERFORM public.transition_payroll_run('a8003000-0000-0000-0000-000000000001', 'approve', null);
  SELECT * INTO v_run FROM public.payroll_runs WHERE id = 'a8003000-0000-0000-0000-000000000001';
  IF v_run.status <> 'approved' OR v_run.approved_by <> 'a8000000-0000-0000-0000-000000000001' THEN
    RAISE EXCEPTION 'FAIL: payroll approval actor was not persisted';
  END IF;
  RAISE NOTICE 'PASS: payroll approval records actor';

  v_invalid := false;
  BEGIN
    PERFORM public.transition_payroll_run('a8003000-0000-0000-0000-000000000001', 'paid', null);
  EXCEPTION WHEN invalid_parameter_value THEN
    v_invalid := true;
  END;
  IF NOT v_invalid THEN RAISE EXCEPTION 'FAIL: payroll was marked paid without a payment reference'; END IF;
  RAISE NOTICE 'PASS: payment reference is required';

  PERFORM public.transition_payroll_run(
    'a8003000-0000-0000-0000-000000000001', 'paid', 'BANK-REF-TEST-001'
  );
  SELECT * INTO v_run FROM public.payroll_runs WHERE id = 'a8003000-0000-0000-0000-000000000001';
  IF v_run.status <> 'paid'
     OR v_run.payment_reference <> 'BANK-REF-TEST-001'
     OR v_run.paid_by <> 'a8000000-0000-0000-0000-000000000001'
     OR v_run.paid_at IS NULL THEN
    RAISE EXCEPTION 'FAIL: payment reconciliation metadata was not persisted';
  END IF;
  RAISE NOTICE 'PASS: payroll closeout records external payment evidence';

  -- Employees can retrieve only their own paid payslip through the narrow RPC.
  PERFORM tests.set_user('a8000000-0000-0000-0000-000000000002');
  IF NOT EXISTS (
    SELECT 1 FROM public.get_my_paid_payslips('a8002000-0000-0000-0000-000000000001')
     WHERE net_salary = 310500
       AND payment_reference = 'BANK-REF-TEST-001'
  ) THEN
    RAISE EXCEPTION 'FAIL: employee cannot retrieve their own paid payslip';
  END IF;
  RAISE NOTICE 'PASS: employee can retrieve own paid payslip';

  -- Multi-business owner must explicitly select B to see their B payslip.
  PERFORM tests.set_user('a8000000-0000-0000-0000-000000000001');
  IF EXISTS (
    SELECT 1 FROM public.get_my_paid_payslips('a8002000-0000-0000-0000-000000000001')
    WHERE payment_reference = 'BANK-REF-TENANT-B'
  ) THEN
    RAISE EXCEPTION 'FAIL: business B payslip leaked into active business A';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.get_my_paid_payslips('a8002000-0000-0000-0000-000000000002')
    WHERE net_salary = 123000 AND payment_reference = 'BANK-REF-TENANT-B'
  ) THEN
    RAISE EXCEPTION 'FAIL: employee cannot retrieve their own business B payslip';
  END IF;
  RAISE NOTICE 'PASS: multi-business payslips follow the selected business';

  PERFORM tests.set_user('a8000000-0000-0000-0000-000000000004');
  IF EXISTS (SELECT 1 FROM public.get_my_paid_payslips('a8002000-0000-0000-0000-000000000001')) THEN
    RAISE EXCEPTION 'FAIL: manager can retrieve another employee payslip';
  END IF;
  RAISE NOTICE 'PASS: payslip RPC does not expose other employees';

  PERFORM tests.set_user('a8000000-0000-0000-0000-000000000003');
  IF EXISTS (SELECT 1 FROM public.get_my_paid_payslips('a8002000-0000-0000-0000-000000000002')) THEN
    RAISE EXCEPTION 'FAIL: cross-tenant user can retrieve a payslip';
  END IF;
  RAISE NOTICE 'PASS: cross-tenant payslip access is denied';
END
$test$;

ROLLBACK;
