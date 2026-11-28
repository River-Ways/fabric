-- Attendance evidence may be read through RLS, but clients cannot forge it.
-- Clock mutations remain available only through the server-verified RPCs.
DO $test$
DECLARE
  v_policy_count integer;
BEGIN
  SELECT count(*) INTO v_policy_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'attendance_records'
    AND cmd = 'SELECT';
  IF v_policy_count <> 1 OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'attendance_records'
      AND cmd <> 'SELECT'
  ) THEN
    RAISE EXCEPTION 'FAIL: attendance_records must have one SELECT policy and no write policies';
  END IF;

  IF has_table_privilege('authenticated', 'public.attendance_records', 'INSERT')
     OR has_table_privilege('authenticated', 'public.attendance_records', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.attendance_records', 'DELETE')
     OR has_table_privilege('anon', 'public.attendance_records', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: attendance_records browser write or anonymous read privilege remains';
  END IF;

  IF NOT has_table_privilege('authenticated', 'public.attendance_records', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: employee attendance read path was removed';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.clock_in_staff(numeric,numeric,numeric,text,text,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.clock_out_staff(numeric,numeric,numeric,text,text,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.resolve_stale_attendance_session(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: verified attendance RPC path was removed';
  END IF;

  RAISE NOTICE 'PASS: attendance writes require verified RPCs; authenticated read remains available';
END
$test$;
