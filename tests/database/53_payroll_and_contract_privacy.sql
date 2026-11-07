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
  ('c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-0000000000a3', 'Payroll Member B', 'payroll-member-b@example.test', 'staff', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_records (id, business_id, staff_id, pay_period, gross_pay, deductions, net_pay)
VALUES
  ('c5300000-0000-4000-8000-000000000201', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000102', '2026-10', 5000, 500, 4500),
  ('c5300000-0000-4000-8000-000000000202', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000103', '2026-10', 9000, 900, 8100)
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
