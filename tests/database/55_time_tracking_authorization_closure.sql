-- Time entry + timesheet authorization closure regression.
DO $verify$
DECLARE
  v_count integer;
  v_bad text;
  v_submit_def text;
  v_public_execute boolean;
  v_submit_config text[];
BEGIN
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.time_entries'::regclass) THEN
    RAISE EXCEPTION 'FAIL: RLS disabled on time_entries';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.timesheets'::regclass) THEN
    RAISE EXCEPTION 'FAIL: RLS disabled on timesheets';
  END IF;

  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'time_entries'
    AND policyname IN ('time_entries_self_select', 'time_entries_management_select');
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'FAIL: expected two time-entry read policies, found %', v_count;
  END IF;
  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'timesheets'
    AND policyname IN (
      'timesheets_self_select_authorized',
      'timesheets_management_select_authorized',
      'timesheets_self_insert_draft',
      'timesheets_self_update_draft'
    );
  IF v_count <> 4 THEN
    RAISE EXCEPTION 'FAIL: expected four timesheet policies, found %', v_count;
  END IF;
  SELECT string_agg(tablename || '.' || policyname, ', ') INTO v_bad
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename IN ('time_entries', 'timesheets')
    AND cmd = 'ALL';
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: broad time-tracking policies remain: %', v_bad;
  END IF;

  IF has_table_privilege('anon', 'public.time_entries', 'SELECT')
     OR has_table_privilege('anon', 'public.time_entries', 'INSERT')
     OR has_table_privilege('anon', 'public.time_entries', 'UPDATE')
     OR has_table_privilege('anon', 'public.time_entries', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: anon retains time-entry privileges';
  END IF;
  IF has_table_privilege('authenticated', 'public.time_entries', 'INSERT')
     OR has_table_privilege('authenticated', 'public.time_entries', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.time_entries', 'DELETE')
     OR has_any_column_privilege('authenticated', 'public.time_entries', 'UPDATE') THEN
    RAISE EXCEPTION 'FAIL: authenticated retains direct time-entry mutation privileges';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.time_entries', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost time-entry reads';
  END IF;

  IF has_table_privilege('authenticated', 'public.daily_time_summaries', 'INSERT')
     OR has_table_privilege('authenticated', 'public.daily_time_summaries', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.daily_time_summaries', 'DELETE')
     OR NOT has_table_privilege('authenticated', 'public.daily_time_summaries', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: daily summaries are not read-only for browser clients';
  END IF;
  IF has_function_privilege('authenticated', 'public.get_time_entries_range(date,date)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.get_time_entries_range(date,date)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.update_daily_summary(date)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.update_daily_summary(date)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: internal time-summary RPC remains browser-callable';
  END IF;
  IF NOT has_function_privilege('service_role', 'public.get_time_entries_range(date,date)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.update_daily_summary(date)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: service_role lost internal time-summary RPC access';
  END IF;

  IF has_table_privilege('anon', 'public.timesheets', 'SELECT')
     OR has_table_privilege('anon', 'public.timesheets', 'INSERT')
     OR has_table_privilege('anon', 'public.timesheets', 'UPDATE')
     OR has_table_privilege('anon', 'public.timesheets', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: anon retains timesheet privileges';
  END IF;
  IF has_table_privilege('authenticated', 'public.timesheets', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: authenticated can delete timesheets';
  END IF;
  IF NOT has_column_privilege('authenticated', 'public.timesheets', 'status', 'INSERT')
     OR NOT has_column_privilege('authenticated', 'public.timesheets', 'status', 'UPDATE') THEN
    RAISE EXCEPTION 'FAIL: staff lost draft/reopened timesheet upsert privileges';
  END IF;
  IF has_column_privilege('authenticated', 'public.timesheets', 'approved_by', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.timesheets', 'approval_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.timesheets', 'total_minutes', 'UPDATE') THEN
    RAISE EXCEPTION 'FAIL: browser can alter timesheet approval or computed fields';
  END IF;

  IF to_regprocedure('public.submit_timesheet(uuid,uuid)') IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: obsolete two-argument submit_timesheet remains callable';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM pg_proc p, LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
    WHERE p.oid = 'public.submit_timesheet(uuid,uuid,timestamptz,timestamptz)'::regprocedure
      AND a.grantee = 0 AND a.privilege_type = 'EXECUTE'
  ) INTO v_public_execute;
  IF has_function_privilege('anon', 'public.submit_timesheet(uuid,uuid,timestamptz,timestamptz)', 'EXECUTE') OR v_public_execute THEN
    RAISE EXCEPTION 'FAIL: public/anon can execute submit_timesheet';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.submit_timesheet(uuid,uuid,timestamptz,timestamptz)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost submit_timesheet';
  END IF;
  IF has_function_privilege('anon', 'public.start_time_tracking(text,uuid,uuid,text[])', 'EXECUTE')
     OR has_function_privilege('anon', 'public.add_manual_time_entry(text,timestamptz,timestamptz,boolean,text[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute a time-entry mutation RPC';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'time_entries'
      AND cmd = 'UPDATE'
  ) THEN
    RAISE EXCEPTION 'FAIL: direct time-entry UPDATE policy remains';
  END IF;
  IF (SELECT count(*) FROM pg_policies WHERE schemaname = 'public' AND tablename = 'time_blocks') <> 0
     OR has_table_privilege('authenticated', 'public.time_blocks', 'SELECT')
     OR has_table_privilege('authenticated', 'public.time_blocks', 'INSERT')
     OR has_table_privilege('authenticated', 'public.time_blocks', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.time_blocks', 'DELETE')
     OR has_any_column_privilege('authenticated', 'public.time_blocks', 'SELECT')
     OR has_any_column_privilege('authenticated', 'public.time_blocks', 'INSERT')
     OR has_any_column_privilege('authenticated', 'public.time_blocks', 'UPDATE') THEN
    RAISE EXCEPTION 'FAIL: unused time_blocks is exposed to browser clients';
  END IF;
  IF has_function_privilege('authenticated', 'public.get_active_time_entry(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.get_active_time_entry(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: arbitrary-staff active-entry helper remains browser-callable';
  END IF;

  SELECT pg_get_functiondef(p.oid), p.proconfig
  INTO v_submit_def, v_submit_config
  FROM pg_proc p WHERE p.oid = 'public.submit_timesheet(uuid,uuid,timestamptz,timestamptz)'::regprocedure;
  IF position('auth.uid()' IN v_submit_def) = 0
     OR position('v_staff.id' IN v_submit_def) = 0
     OR position('604800' IN v_submit_def) = 0
     OR position('week_end <> ts.week_start + 6' IN v_submit_def) = 0
     OR position('v_week_start_utc' IN v_submit_def) = 0
     OR position('14 hours' IN v_submit_def) = 0
     OR position('12 hours' IN v_submit_def) = 0
     OR NOT (COALESCE(v_submit_config, '{}'::text[]) @> ARRAY['search_path=public']) THEN
    RAISE EXCEPTION 'FAIL: submit_timesheet caller guard/search_path missing';
  END IF;

  SELECT string_agg(p.proname, ', ')
  INTO v_bad
  FROM pg_proc p
  WHERE p.oid IN (
    'public.recompute_timesheet_totals(uuid)'::regprocedure,
    'public.timesheet_recompute_on_entry_change()'::regprocedure,
    'public.start_time_tracking(text,uuid,uuid,text[])'::regprocedure,
    'public.stop_time_tracking()'::regprocedure,
    'public.get_active_time_entry()'::regprocedure,
    'public.add_manual_time_entry(text,timestamptz,timestamptz,boolean,text[])'::regprocedure,
    'public.submit_timesheet(uuid,uuid,timestamptz,timestamptz)'::regprocedure
  )
  AND NOT (
    COALESCE(p.proconfig, '{}'::text[])
      @> ARRAY['search_path=pg_catalog, public, pg_temp']
  );
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: SECURITY DEFINER time-tracking functions lack pinned search_path: %', v_bad;
  END IF;

  IF has_function_privilege('anon', 'public.start_time_tracking(text,uuid,uuid,text[])', 'EXECUTE')
     OR has_function_privilege('anon', 'public.stop_time_tracking()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.get_active_time_entry()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.add_manual_time_entry(text,timestamptz,timestamptz,boolean,text[])', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.start_time_tracking(text,uuid,uuid,text[])', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.stop_time_tracking()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.get_active_time_entry()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.add_manual_time_entry(text,timestamptz,timestamptz,boolean,text[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: time-tracking RPC browser execution grants are incorrect';
  END IF;

  RAISE NOTICE 'PASS: time entries are read-only to browser clients; own timesheet submission is guarded';
END
$verify$;
