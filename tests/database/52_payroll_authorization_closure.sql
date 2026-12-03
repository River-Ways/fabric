-- Regression: payroll access must be role-gated, not merely tenant-scoped.
-- Run after the complete migration chain and all lexical-last closure migrations.

DO $verify$
DECLARE
  v_count integer;
  v_bad text;
  v_missing text;
BEGIN
  SELECT count(*) INTO v_count
  FROM pg_class
  WHERE oid IN ('public.payroll_runs'::regclass, 'public.payroll_items'::regclass)
    AND relrowsecurity;
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'FAIL: RLS must be enabled on payroll_runs and payroll_items (found %)', v_count;
  END IF;

  SELECT string_agg(format('%s.%s (%s)', tablename, policyname, cmd), ', ')
    INTO v_bad
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename IN ('payroll_runs', 'payroll_items')
    AND cmd = 'ALL';
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: broad FOR ALL payroll policies remain: %', v_bad;
  END IF;

  SELECT string_agg(required.policyname, ', ')
    INTO v_missing
  FROM (VALUES
    ('payroll_runs_authorized_select'),
    ('payroll_runs_authorized_insert'),
    ('payroll_runs_authorized_update'),
    ('payroll_runs_authorized_delete'),
    ('payroll_items_authorized_select'),
    ('payroll_items_authorized_insert'),
    ('payroll_items_authorized_update'),
    ('payroll_items_authorized_delete')
  ) AS required(policyname)
  WHERE NOT EXISTS (
    SELECT 1 FROM pg_policies p
    WHERE p.schemaname = 'public'
      AND p.policyname = required.policyname
  );
  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: missing payroll authorization policies: %', v_missing;
  END IF;

  -- There must be exactly one policy per command per table. This also
  -- catches a future permissive policy being OR-combined with these controls.
  SELECT count(*) INTO v_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename IN ('payroll_runs', 'payroll_items');
  IF v_count <> 8 THEN
    RAISE EXCEPTION 'FAIL: expected exactly 8 payroll policies, found %', v_count;
  END IF;

  -- Read policies must match the UI's view roles.
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('payroll_runs', 'payroll_items')
      AND cmd = 'SELECT'
      AND (
        position('manager' IN lower(COALESCE(qual, ''))) = 0
        OR position('owner' IN lower(COALESCE(qual, ''))) = 0
        OR position('admin' IN lower(COALESCE(qual, ''))) = 0
      )
  ) THEN
    RAISE EXCEPTION 'FAIL: payroll SELECT policy does not match owner/admin/manager view roles';
  END IF;

  -- INSERT checks WITH CHECK; UPDATE checks both old and new rows; DELETE
  -- checks USING. Inspect both expressions rather than accepting either one.
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('payroll_runs', 'payroll_items')
      AND cmd = 'INSERT'
      AND (
        position('owner' IN lower(COALESCE(with_check, ''))) = 0
        OR position('admin' IN lower(COALESCE(with_check, ''))) = 0
      )
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('payroll_runs', 'payroll_items')
      AND cmd = 'UPDATE'
      AND (
        position('owner' IN lower(COALESCE(qual, ''))) = 0
        OR position('admin' IN lower(COALESCE(qual, ''))) = 0
        OR position('owner' IN lower(COALESCE(with_check, ''))) = 0
        OR position('admin' IN lower(COALESCE(with_check, ''))) = 0
      )
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('payroll_runs', 'payroll_items')
      AND cmd = 'DELETE'
      AND (
        position('owner' IN lower(COALESCE(qual, ''))) = 0
        OR position('admin' IN lower(COALESCE(qual, ''))) = 0
      )
  ) THEN
    RAISE EXCEPTION 'FAIL: payroll write policy is not owner/admin scoped in every applicable expression';
  END IF;

  -- Bank account details must not be selectable by browser roles. The
  -- payroll UI does not currently consume these fields; service-role payment
  -- processing remains outside the authenticated browser grant.
  IF has_column_privilege('anon', 'public.payroll_items', 'bank_name', 'SELECT')
     OR has_column_privilege('anon', 'public.payroll_items', 'account_number', 'SELECT')
     OR has_column_privilege('authenticated', 'public.payroll_items', 'bank_name', 'SELECT')
     OR has_column_privilege('authenticated', 'public.payroll_items', 'account_number', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: browser/public roles can read payroll bank details';
  END IF;
  IF NOT has_column_privilege('authenticated', 'public.payroll_items', 'net_salary', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: authenticated payroll viewers lost access to net_salary';
  END IF;

  -- The active Loans surface uses public.loans. Authenticated access is
  -- intentionally granted and constrained by the four command-specific RLS
  -- policies asserted below; anonymous access is not permitted.
  IF has_table_privilege('anon', 'public.loans', 'SELECT')
     OR has_table_privilege('anon', 'public.loans', 'INSERT')
     OR has_table_privilege('anon', 'public.loans', 'UPDATE')
     OR has_table_privilege('anon', 'public.loans', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: anonymous role retains access to loans';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.loans', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: authenticated Loans surface lost SELECT privilege';
  END IF;

  -- Legacy repayment rows are not consumed by the current UI or client RPCs.
  -- They must remain inaccessible to both browser roles.
  IF has_table_privilege('anon', 'public.loan_repayments', 'SELECT')
     OR has_table_privilege('anon', 'public.loan_repayments', 'INSERT')
     OR has_table_privilege('anon', 'public.loan_repayments', 'UPDATE')
     OR has_table_privilege('anon', 'public.loan_repayments', 'DELETE')
     OR has_table_privilege('authenticated', 'public.loan_repayments', 'SELECT')
     OR has_table_privilege('authenticated', 'public.loan_repayments', 'INSERT')
     OR has_table_privilege('authenticated', 'public.loan_repayments', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.loan_repayments', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: browser roles retain access to unused loan repayment table';
  END IF;

  -- The loans screen is manager-readable but only owner/admin writable.
  SELECT count(*) INTO v_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'loans'
    AND policyname LIKE 'loans_authorized_%';
  IF v_count <> 4 THEN
    RAISE EXCEPTION 'FAIL: expected 4 command-specific loan policies, found %', v_count;
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'loans'
      AND cmd = 'ALL'
  ) THEN
    RAISE EXCEPTION 'FAIL: broad loan policy remains';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'loans'
      AND cmd = 'SELECT'
      AND (
        position('manager' IN lower(COALESCE(qual, ''))) = 0
        OR position('owner' IN lower(COALESCE(qual, ''))) = 0
        OR position('admin' IN lower(COALESCE(qual, ''))) = 0
      )
  ) THEN
    RAISE EXCEPTION 'FAIL: loan SELECT policy is not owner/admin/manager scoped';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'loans'
      AND cmd = 'INSERT'
      AND (
        position('owner' IN lower(COALESCE(with_check, ''))) = 0
        OR position('admin' IN lower(COALESCE(with_check, ''))) = 0
      )
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'loans'
      AND cmd = 'UPDATE'
      AND (
        position('owner' IN lower(COALESCE(qual, ''))) = 0
        OR position('admin' IN lower(COALESCE(qual, ''))) = 0
        OR position('owner' IN lower(COALESCE(with_check, ''))) = 0
        OR position('admin' IN lower(COALESCE(with_check, ''))) = 0
      )
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'loans'
      AND cmd = 'DELETE'
      AND (
        position('owner' IN lower(COALESCE(qual, ''))) = 0
        OR position('admin' IN lower(COALESCE(qual, ''))) = 0
      )
  ) THEN
    RAISE EXCEPTION 'FAIL: loan write policy is not owner/admin scoped';
  END IF;
  IF has_table_privilege('anon', 'public.loan_repayments', 'SELECT')
     OR has_table_privilege('anon', 'public.loan_repayments', 'INSERT')
     OR has_table_privilege('anon', 'public.loan_repayments', 'UPDATE')
     OR has_table_privilege('anon', 'public.loan_repayments', 'DELETE')
     OR has_table_privilege('authenticated', 'public.loan_repayments', 'SELECT')
     OR has_table_privilege('authenticated', 'public.loan_repayments', 'INSERT')
     OR has_table_privilege('authenticated', 'public.loan_repayments', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.loan_repayments', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: browser roles retain access to unused loan repayment table';
  END IF;

  -- The historical caller-controlled bootstrap overload is server-only.
  -- The canonical three-argument function remains the authenticated signup API.
  IF to_regprocedure('public.bootstrap_business(text,text,text,text)') IS NOT NULL THEN
    IF has_function_privilege('anon', 'public.bootstrap_business(text,text,text,text)', 'EXECUTE')
       OR has_function_privilege('authenticated', 'public.bootstrap_business(text,text,text,text)', 'EXECUTE')
       OR has_function_privilege('PUBLIC', 'public.bootstrap_business(text,text,text,text)', 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: legacy caller-controlled bootstrap_business remains browser-executable';
    END IF;
    IF NOT has_function_privilege('service_role', 'public.bootstrap_business(text,text,text,text)', 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: legacy bootstrap_business lost its trusted service-role contract';
    END IF;
  END IF;

  RAISE NOTICE 'PASS: payroll RLS is command-specific and role-gated';
END
$verify$;
