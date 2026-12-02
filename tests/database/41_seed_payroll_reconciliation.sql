-- CI-only fixture: applied after payroll tables exist and immediately
-- before 20260818130000_reconcile_duplicate_tables.sql. Never run on production.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('a1000000-0000-4000-8000-000000000001', 'Payroll Reconciliation Test Org');

INSERT INTO public.businesses (id, name, organization_id, entity_type)
VALUES (
  'a1000000-0000-4000-8000-000000000002',
  'Payroll Reconciliation Test Business',
  'a1000000-0000-4000-8000-000000000001',
  'company'
);

INSERT INTO public.staff (id, business_id, user_id, name, email, role, active)
VALUES (
  'a1000000-0000-4000-8000-000000000003',
  'a1000000-0000-4000-8000-000000000002',
  'a1000000-0000-4000-8000-000000000004',
  'Payroll Test Staff',
  'payroll-reconciliation@example.invalid',
  'owner',
  true
);

INSERT INTO public.payroll_runs (id, business_id, period_start, period_end, status)
VALUES (
  'a1000000-0000-4000-8000-000000000005',
  'a1000000-0000-4000-8000-000000000002',
  DATE '2026-01-01',
  DATE '2026-01-31',
  'approved'
);

INSERT INTO public.payroll_entries (
  id, payroll_run_id, staff_id, basic_salary, allowances, bonuses,
  pension, paye, nhf, nsitf, other_deductions, status, created_at
) VALUES (
  'a1000000-0000-4000-8000-000000000006',
  'a1000000-0000-4000-8000-000000000005',
  'a1000000-0000-4000-8000-000000000003',
  100000.00, 10000.00, 5000.00,
  8000.00, 2000.00, 2500.00, 1000.00, 500.00,
  'approved', TIMESTAMPTZ '2026-01-31 12:00:00+00'
);

COMMIT;
