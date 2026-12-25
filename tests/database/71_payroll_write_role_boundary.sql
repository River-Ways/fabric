-- Payroll runs and item writes are restricted to owner/admin at the DB layer.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('ae100000-0000-0000-0000-000000000001', 'payroll-owner@example.test'),
  ('ae100000-0000-0000-0000-000000000002', 'payroll-staff@example.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name)
VALUES ('ae200000-0000-0000-0000-000000000001', 'Payroll test org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id)
VALUES ('ae300000-0000-0000-0000-000000000001', 'Payroll test business', 'ae200000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, is_active, active)
VALUES
  ('ae400000-0000-0000-0000-000000000001', 'ae300000-0000-0000-0000-000000000001', 'ae100000-0000-0000-0000-000000000001', 'payroll-owner@example.test', 'Payroll Owner', 'Payroll Owner', 'owner', 'owner', true, true),
  ('ae400000-0000-0000-0000-000000000002', 'ae300000-0000-0000-0000-000000000001', 'ae100000-0000-0000-0000-000000000002', 'payroll-staff@example.test', 'Payroll Staff', 'Payroll Staff', 'staff', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_runs (id, business_id, period_start, period_end, status)
VALUES ('ae500000-0000-0000-0000-000000000001', 'ae300000-0000-0000-0000-000000000001', DATE '2026-12-01', DATE '2026-12-31', 'draft')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_items (id, payroll_run_id, staff_id, basic_salary)
VALUES ('ae600000-0000-0000-0000-000000000001', 'ae500000-0000-0000-0000-000000000001', 'ae400000-0000-0000-0000-000000000002', 100000)
ON CONFLICT (id) DO NOTHING;

-- The duplicate-numbered infrastructure migration also created payroll_entries.
INSERT INTO public.payroll_entries (id, payroll_run_id, staff_id, basic_salary)
VALUES ('ae600000-0000-0000-0000-000000000002', 'ae500000-0000-0000-0000-000000000001', 'ae400000-0000-0000-0000-000000000002', 100000)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"ae100000-0000-0000-0000-000000000002","role":"authenticated"}', false);

DO $staff_denial$
DECLARE affected integer;
BEGIN
  UPDATE public.payroll_runs SET status='paid' WHERE id='ae500000-0000-0000-0000-000000000001';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN RAISE EXCEPTION 'FAIL: ordinary staff updated payroll run'; END IF;

  DELETE FROM public.payroll_runs WHERE id='ae500000-0000-0000-0000-000000000001';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN RAISE EXCEPTION 'FAIL: ordinary staff deleted payroll run'; END IF;

  BEGIN
    INSERT INTO public.payroll_runs (business_id, period_start, period_end, status)
    VALUES ('ae300000-0000-0000-0000-000000000001', DATE '2027-01-01', DATE '2027-01-31', 'draft');
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: ordinary staff payroll-run insert denied';
  END;

  BEGIN
    INSERT INTO public.payroll_items (payroll_run_id, staff_id, basic_salary)
    VALUES ('ae500000-0000-0000-0000-000000000001', 'ae400000-0000-0000-0000-000000000002', 200000);
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: ordinary staff payroll-item insert denied';
  END;

  UPDATE public.payroll_entries SET basic_salary=300000
  WHERE id='ae600000-0000-0000-0000-000000000002';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN RAISE EXCEPTION 'FAIL: ordinary staff updated payroll entry'; END IF;

  DELETE FROM public.payroll_entries WHERE id='ae600000-0000-0000-0000-000000000002';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN RAISE EXCEPTION 'FAIL: ordinary staff deleted payroll entry'; END IF;

  BEGIN
    INSERT INTO public.payroll_entries (payroll_run_id, staff_id, basic_salary)
    VALUES ('ae500000-0000-0000-0000-000000000001', 'ae400000-0000-0000-0000-000000000002', 200000);
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: ordinary staff payroll-entry insert denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: ordinary staff inserted payroll entry';
END
$staff_denial$;

SELECT set_config('request.jwt.claims',
  '{"sub":"ae100000-0000-0000-0000-000000000001","role":"authenticated"}', false);

DO $owner_positive$
DECLARE affected integer;
BEGIN
  UPDATE public.payroll_runs SET status='approved', approved_by='ae400000-0000-0000-0000-000000000001'
  WHERE id='ae500000-0000-0000-0000-000000000001';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 1 THEN RAISE EXCEPTION 'FAIL: owner could not update payroll run'; END IF;
  RAISE NOTICE 'PASS: owner payroll management allowed';
END
$owner_positive$;

RESET ROLE;
DO $persisted$
BEGIN
  IF (SELECT status FROM public.payroll_runs WHERE id='ae500000-0000-0000-0000-000000000001') <> 'approved' THEN
    RAISE EXCEPTION 'FAIL: owner payroll update did not persist';
  END IF;
  IF (SELECT count(*) FROM public.payroll_items WHERE id='ae600000-0000-0000-0000-000000000001') <> 1 THEN
    RAISE EXCEPTION 'FAIL: payroll item fixture changed unexpectedly';
  END IF;
  IF (SELECT count(*) FROM public.payroll_entries WHERE id='ae600000-0000-0000-0000-000000000002') <> 1 THEN
    RAISE EXCEPTION 'FAIL: payroll entry fixture changed unexpectedly';
  END IF;
  RAISE NOTICE 'PASS: payroll role boundary and persisted state';
END
$persisted$;

ROLLBACK;
