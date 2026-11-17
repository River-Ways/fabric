-- Branch authorization and unused assignment-table regression.
DO $verify$
DECLARE v_count integer; v_bad text;
BEGIN
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.branches'::regclass) THEN
    RAISE EXCEPTION 'FAIL: RLS disabled on branches';
  END IF;
  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'branches'
    AND policyname LIKE 'branches_authorized_%';
  IF v_count <> 4 THEN RAISE EXCEPTION 'FAIL: expected four branch policies, found %', v_count; END IF;
  IF EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = 'branches' AND cmd = 'ALL') THEN
    RAISE EXCEPTION 'FAIL: broad branch policy remains';
  END IF;
  IF has_table_privilege('anon', 'public.staff_branch_assignments', 'SELECT')
     OR has_table_privilege('anon', 'public.staff_branch_assignments', 'INSERT')
     OR has_table_privilege('anon', 'public.staff_branch_assignments', 'UPDATE')
     OR has_table_privilege('anon', 'public.staff_branch_assignments', 'DELETE')
     OR has_table_privilege('authenticated', 'public.staff_branch_assignments', 'SELECT')
     OR has_table_privilege('authenticated', 'public.staff_branch_assignments', 'INSERT')
     OR has_table_privilege('authenticated', 'public.staff_branch_assignments', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.staff_branch_assignments', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: browser roles retain access to unused branch assignment table';
  END IF;
  RAISE NOTICE 'PASS: branch access is role-scoped and assignments remain internal';
END
$verify$;
