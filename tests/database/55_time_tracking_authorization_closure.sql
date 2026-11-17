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

  SELECT pg_get_functiondef(p.oid), p.proconfig
  INTO v_submit_def, v_submit_config
  FROM pg_proc p WHERE p.oid = 'public.submit_timesheet(uuid,uuid,timestamptz,timestamptz)'::regprocedure;
  IF position('auth.uid()' IN v_submit_def) = 0
     OR position('v_staff.id' IN v_submit_def) = 0
     OR NOT (COALESCE(v_submit_config, '{}'::text[]) @> ARRAY['search_path=public']) THEN
    RAISE EXCEPTION 'FAIL: submit_timesheet caller guard/search_path missing';
  END IF;

  RAISE NOTICE 'PASS: time entries are read-only to browser clients; own timesheet submission is guarded';
END
$verify$;
