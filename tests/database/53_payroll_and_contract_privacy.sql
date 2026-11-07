-- Regression: payroll and employment contracts are private to the employee
-- and authorized management, not all members of the same business.
\set ON_ERROR_STOP on

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

INSERT INTO public.organizations (id, name)
VALUES ('c5300000-0000-4000-8000-000000000001', 'Payroll Privacy Test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id, slug)
VALUES ('c5300000-0000-4000-8000-000000000001', 'Payroll Privacy Test', 'c5300000-0000-4000-8000-000000000001', 'payroll-privacy-test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email) VALUES
  ('c5300000-0000-4000-8000-0000000000a1', 'payroll-owner@example.test'),
  ('c5300000-0000-4000-8000-0000000000a2', 'payroll-member-a@example.test'),
  ('c5300000-0000-4000-8000-0000000000a3', 'payroll-member-b@example.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, email, role, is_active)
VALUES
  ('c5300000-0000-4000-8000-000000000101', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-0000000000a1', 'Payroll Owner', 'payroll-owner@example.test', 'owner', true),
  ('c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-0000000000a2', 'Payroll Member A', 'payroll-member-a@example.test', 'staff', true),
  ('c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-0000000000a3', 'Payroll Member B', 'payroll-member-b@example.test', 'staff', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_records (id, business_id, staff_id, pay_period, gross_pay, deductions, net_pay)
VALUES
  ('c5300000-0000-4000-8000-000000000201', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000102', '2026-10', 5000, 500, 4500),
  ('c5300000-0000-4000-8000-000000000202', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000103', '2026-10', 9000, 900, 8100)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_runs (id, business_id, period_start, period_end)
VALUES ('c5300000-0000-4000-8000-000000000401', 'c5300000-0000-4000-8000-000000000001', date '2026-10-01', date '2026-10-31')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_items (id, payroll_run_id, staff_id, basic_salary, net_salary, account_number)
VALUES
  ('c5300000-0000-4000-8000-000000000501', 'c5300000-0000-4000-8000-000000000401', 'c5300000-0000-4000-8000-000000000102', 5000, 4500, '0001112223'),
  ('c5300000-0000-4000-8000-000000000502', 'c5300000-0000-4000-8000-000000000401', 'c5300000-0000-4000-8000-000000000103', 9000, 8100, '0009998887')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.avenize_payroll_runs (id, business_id, period_start, period_end)
VALUES ('c5300000-0000-4000-8000-000000000411', 'c5300000-0000-4000-8000-000000000001', date '2026-10-01', date '2026-10-31')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.avenize_payroll_lines (id, payroll_run_id, business_id, employee_id, gross_pay, net_pay)
VALUES
  ('c5300000-0000-4000-8000-000000000511', 'c5300000-0000-4000-8000-000000000411', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000102', 5000, 4500),
  ('c5300000-0000-4000-8000-000000000512', 'c5300000-0000-4000-8000-000000000411', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000103', 9000, 8100)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.leave_types (id, business_id, name, code, days_per_year)
VALUES ('c5300000-0000-4000-8000-000000000421', 'c5300000-0000-4000-8000-000000000001', 'Annual Leave', 'ANNUAL', 21)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.leave_balances (id, staff_id, leave_type_id, year, total_days, used_days)
VALUES
  ('c5300000-0000-4000-8000-000000000521', 'c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000421', 2026, 21, 2),
  ('c5300000-0000-4000-8000-000000000522', 'c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-000000000421', 2026, 21, 3)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.leave_requests (id, staff_id, leave_type_id, start_date, end_date, days_requested, reason, business_id)
VALUES
  ('c5300000-0000-4000-8000-000000000601', 'c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000421', date '2026-11-10', date '2026-11-12', 3, 'Member A leave', 'c5300000-0000-4000-8000-000000000001'),
  ('c5300000-0000-4000-8000-000000000602', 'c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-000000000421', date '2026-11-17', date '2026-11-19', 3, 'Member B leave', 'c5300000-0000-4000-8000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.attendance_records (id, staff_id, business_id, date, status)
VALUES
  ('c5300000-0000-4000-8000-000000000701', 'c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000001', date '2026-10-01', 'present'),
  ('c5300000-0000-4000-8000-000000000702', 'c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-000000000001', date '2026-10-01', 'present')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.performance_reviews (id, staff_id, review_period, rating_overall, strengths)
VALUES
  ('c5300000-0000-4000-8000-000000000801', 'c5300000-0000-4000-8000-000000000102', '2026-Q3', 4, 'Member A strengths'),
  ('c5300000-0000-4000-8000-000000000802', 'c5300000-0000-4000-8000-000000000103', '2026-Q3', 3, 'Member B strengths')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_contracts (id, staff_id, start_date, salary_amount)
VALUES
  ('c5300000-0000-4000-8000-000000000301', 'c5300000-0000-4000-8000-000000000102', date '2026-01-01', 5000),
  ('c5300000-0000-4000-8000-000000000302', 'c5300000-0000-4000-8000-000000000103', date '2026-01-01', 9000)
ON CONFLICT (id) DO NOTHING;

-- Ordinary employee: own payroll and contract only.
SELECT set_config('request.jwt.claims', '{"sub":"c5300000-0000-4000-8000-0000000000a2","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

DO $member$
DECLARE v_count integer; v_updated integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.payroll_records;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see % payroll rows; expected own row only', v_count;
  END IF;

  UPDATE public.payroll_records
     SET net_pay = 1
   WHERE id = 'c5300000-0000-4000-8000-000000000202';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff updated another employee payroll record';
  END IF;

  SELECT count(*) INTO v_count FROM public.staff_contracts;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see % contracts; expected own contract only', v_count;
  END IF;
END
$member$;

RESET ROLE;
RESET "request.jwt.claims";

-- Owner: business-wide payroll and contracts remain available.
SELECT set_config('request.jwt.claims', '{"sub":"c5300000-0000-4000-8000-0000000000a1","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

DO $owner$
DECLARE v_payroll integer; v_contracts integer;
BEGIN
  SELECT count(*) INTO v_payroll FROM public.payroll_records;
  SELECT count(*) INTO v_contracts FROM public.staff_contracts;
  IF v_payroll <> 2 OR v_contracts <> 2 THEN
    RAISE EXCEPTION 'FAIL: owner visibility incomplete (payroll %, contracts %)', v_payroll, v_contracts;
  END IF;
  RAISE NOTICE 'PASS: payroll and contract privacy boundaries hold';
END
$owner$;

RESET ROLE;
RESET "request.jwt.claims";

ROLLBACK;
