-- Private HR records must not be directly accessible through PostgREST.
-- offboard_staff remains the guarded SECURITY DEFINER write path.
DO $test$
DECLARE
  v_table text;
  v_count integer;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'staff_documents',
    'staff_offboarding_cases',
    'staff_offboarding_items',
    'attendance_settings',
    'attendance_summary',
    'leave_request_history',
    'staff_secondary_roles',
    'avenize_payroll_runs',
    'avenize_payroll_lines'
  ]
  LOOP
    IF NOT (
      SELECT c.relrowsecurity
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relname = v_table
    ) THEN
      RAISE EXCEPTION 'FAIL: RLS disabled on %', v_table;
    END IF;

    SELECT count(*) INTO v_count
    FROM pg_policies
    WHERE schemaname = 'public' AND tablename = v_table;
    IF v_count <> 0 THEN
      RAISE EXCEPTION 'FAIL: % has % browser policies', v_table, v_count;
    END IF;

    IF has_table_privilege('authenticated', format('public.%I', v_table), 'SELECT')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'INSERT')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'UPDATE')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'DELETE')
       OR has_table_privilege('anon', format('public.%I', v_table), 'SELECT') THEN
      RAISE EXCEPTION 'FAIL: browser privileges remain on %', v_table;
    END IF;
  END LOOP;

  IF NOT has_function_privilege(
    'authenticated',
    'public.offboard_staff(uuid,uuid,text,timestamptz)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'FAIL: offboard_staff RPC no longer callable';
  END IF;

  IF (
    SELECT count(*)
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('get_staff_roles', 'set_active_role', 'clear_active_role')
      AND p.prosecdef
      AND COALESCE(array_to_string(p.proconfig, ','), '') ILIKE
          '%search_path=pg_catalog, public, pg_temp%'
  ) <> 3 THEN
    RAISE EXCEPTION 'FAIL: role-switching SECURITY DEFINER RPC search_path is not pinned';
  END IF;

  RAISE NOTICE 'PASS: private HR backing tables are inaccessible directly; guarded RPC paths remain available';
END
$test$;
