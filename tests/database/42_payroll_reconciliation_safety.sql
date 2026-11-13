-- Payroll reconciliation preservation and fail-closed contract.
-- Runs after the full fresh migration chain on PostgreSQL 15/17.
-- The legacy source must be retained, inaccessible to application roles,
-- and exactly represented in the canonical payroll_items table.

BEGIN;

DO $payroll_archive$
DECLARE
  v_archive regclass := to_regclass('public.payroll_entries_legacy_archive');
  v_source regclass := to_regclass('public.payroll_entries');
  v_enabled boolean;
  v_forced boolean;
  v_mismatches bigint;
  v_bad_grants boolean;
  v_generated bigint;
  v_unique boolean;
  v_status_not_null boolean;
  v_policy_count bigint;
  v_archive_rows bigint;
  v_canonical_rows bigint;
  v_gross numeric;
  v_deductions numeric;
  v_net numeric;
  v_recurring regclass := to_regclass('public.recurring_costs');
  v_constraint text;
BEGIN
  IF v_recurring IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: recurring_costs remains after empty-source reconciliation';
  END IF;

  IF v_archive IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: payroll_entries_legacy_archive is missing; source data was not retained';
  END IF;

  SELECT count(*) INTO v_archive_rows FROM public.payroll_entries_legacy_archive;
  SELECT count(*) INTO v_canonical_rows FROM public.payroll_items
  WHERE id = 'a1000000-0000-4000-8000-000000000006';
  IF v_archive_rows <> 1 OR v_canonical_rows <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: expected one seeded source row in archive and canonical table; archive %, canonical %',
      v_archive_rows, v_canonical_rows;
  END IF;

  SELECT gross_salary, total_deductions, net_salary
    INTO v_gross, v_deductions, v_net
  FROM public.payroll_items
  WHERE id = 'a1000000-0000-4000-8000-000000000006';
  IF v_gross IS DISTINCT FROM 115000.00
     OR v_deductions IS DISTINCT FROM 14000.00
     OR v_net IS DISTINCT FROM 101000.00 THEN
    RAISE EXCEPTION 'TEST FAIL: payroll totals were not recomputed correctly (gross %, deductions %, net %)',
      v_gross, v_deductions, v_net;
  END IF;

  IF v_source IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: live payroll_entries table still exists after reconciliation';
  END IF;

  SELECT c.relrowsecurity, c.relforcerowsecurity
    INTO v_enabled, v_forced
  FROM pg_class c
  WHERE c.oid = v_archive;

  IF v_enabled IS NOT TRUE OR v_forced IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: payroll archive must have ENABLE and FORCE ROW LEVEL SECURITY';
  END IF;

  SELECT
    has_table_privilege('anon', v_archive, 'ALL')
    OR has_table_privilege('authenticated', v_archive, 'ALL')
    OR has_table_privilege('service_role', v_archive, 'ALL')
  INTO v_bad_grants;

  IF v_bad_grants THEN
    RAISE EXCEPTION 'TEST FAIL: an application role retains access to the payroll archive';
  END IF;

  SELECT count(*) INTO v_policy_count
  FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'payroll_entries_legacy_archive';

  IF v_policy_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: payroll archive unexpectedly has % row policies', v_policy_count;
  END IF;

  SELECT (is_nullable = 'NO') INTO v_status_not_null
  FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'payroll_items'
    AND column_name = 'status';

  IF v_status_not_null IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: canonical payroll status must be NOT NULL';
  END IF;

  SELECT count(*) INTO v_mismatches
  FROM public.payroll_entries_legacy_archive pe
  LEFT JOIN public.payroll_items pi ON pi.id = pe.id
  WHERE pi.id IS NULL
     OR pi.payroll_run_id IS DISTINCT FROM pe.payroll_run_id
     OR pi.staff_id IS DISTINCT FROM pe.staff_id
     OR pi.basic_salary IS DISTINCT FROM pe.basic_salary
     OR pi.allowances IS DISTINCT FROM pe.allowances
     OR pi.bonuses IS DISTINCT FROM pe.bonuses
     OR pi.pension IS DISTINCT FROM pe.pension
     OR pi.paye IS DISTINCT FROM pe.paye
     OR pi.nhf IS DISTINCT FROM pe.nhf
     OR pi.nsitf IS DISTINCT FROM pe.nsitf
     OR pi.other_deductions IS DISTINCT FROM pe.other_deductions
     OR pi.status IS DISTINCT FROM COALESCE(pe.status, 'pending')
     OR pi.created_at IS DISTINCT FROM pe.created_at
     OR pi.gross_salary IS DISTINCT FROM pe.gross_salary
     OR pi.total_deductions IS DISTINCT FROM pe.total_deductions
     OR pi.net_salary IS DISTINCT FROM pe.net_salary;

  IF v_mismatches > 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % archived payroll rows are not exactly represented in payroll_items', v_mismatches;
  END IF;

  SELECT count(*) INTO v_generated
  FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name = 'payroll_items'
    AND column_name IN ('gross_salary', 'total_deductions', 'net_salary')
    AND is_generated = 'ALWAYS';

  IF v_generated <> 3 THEN
    RAISE EXCEPTION 'TEST FAIL: expected three server-generated payroll totals, found %', v_generated;
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.payroll_items'::regclass
      AND conname = 'payroll_items_run_staff_uniq'
      AND contype = 'u'
  ) INTO v_unique;

  IF v_unique IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: canonical payroll_items lacks its run/staff uniqueness constraint';
  END IF;

  SELECT pg_get_constraintdef(oid) INTO v_constraint
  FROM pg_constraint
  WHERE conrelid = 'public.payroll_items'::regclass
    AND conname = 'payroll_items_run_staff_uniq';
  IF v_constraint <> 'UNIQUE (payroll_run_id, staff_id)' THEN
    RAISE EXCEPTION 'TEST FAIL: payroll run/staff uniqueness constraint has unexpected definition: %', v_constraint;
  END IF;

  SELECT pg_get_constraintdef(oid) INTO v_constraint
  FROM pg_constraint
  WHERE conrelid = 'public.payroll_items'::regclass
    AND conname = 'payroll_items_status_check';
  IF v_constraint IS NULL
     OR position('pending' in v_constraint) = 0
     OR position('approved' in v_constraint) = 0
     OR position('paid' in v_constraint) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: payroll status constraint is missing expected states: %', v_constraint;
  END IF;

  RAISE NOTICE 'ok: payroll source rows are preserved, reconciled, and archived behind deny-by-default access';
END
$payroll_archive$;

ROLLBACK;
