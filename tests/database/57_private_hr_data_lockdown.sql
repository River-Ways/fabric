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

  -- Check exact signatures rather than proname counts: historical overloads
  -- must not make this assertion pass or fail accidentally.
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = to_regprocedure('public.get_staff_roles(uuid)')
      AND p.prosecdef
      AND p.proconfig @> ARRAY['search_path=pg_catalog, public, pg_temp']
  ) THEN
    RAISE EXCEPTION 'FAIL: get_staff_roles(uuid) lacks pinned SECURITY DEFINER search_path';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = to_regprocedure('public.set_active_role(uuid,text)')
      AND p.prosecdef
      AND p.proconfig @> ARRAY['search_path=pg_catalog, public, pg_temp']
  ) THEN
    RAISE EXCEPTION 'FAIL: set_active_role(uuid,text) lacks pinned SECURITY DEFINER search_path';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = to_regprocedure('public.clear_active_role(uuid)')
      AND p.prosecdef
      AND p.proconfig @> ARRAY['search_path=pg_catalog, public, pg_temp']
  ) THEN
    RAISE EXCEPTION 'FAIL: clear_active_role(uuid) lacks pinned SECURITY DEFINER search_path';
  END IF;

  RAISE NOTICE 'PASS: private HR backing tables are inaccessible directly; guarded RPC paths remain available';
END
$test$;
