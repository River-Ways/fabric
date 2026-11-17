-- Regression: automation migration grants only the objects it owns.
-- A blanket GRANT ... ON ALL TABLES/FUNCTIONS makes replay ACLs depend on
-- which later migrations have already created objects.

DO $$
DECLARE
  v_missing TEXT;
BEGIN
  SELECT string_agg(t.table_name, ', ' ORDER BY t.table_name)
    INTO v_missing
  FROM (VALUES
    ('webhook_logs'),
    ('automation_runs'),
    ('notifications'),
    ('recognition')
  ) AS t(table_name)
  WHERE to_regclass(format('public.%I', t.table_name)) IS NOT NULL
    AND NOT (
      has_table_privilege('service_role', format('public.%I', t.table_name), 'SELECT')
      AND has_table_privilege('service_role', format('public.%I', t.table_name), 'INSERT')
      AND has_table_privilege('service_role', format('public.%I', t.table_name), 'UPDATE')
      AND has_table_privilege('service_role', format('public.%I', t.table_name), 'DELETE')
    );

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: service_role lost expected automation table grants: %', v_missing;
  END IF;

  IF to_regprocedure('public.increment_automation_stats(uuid,integer)') IS NOT NULL
     AND NOT has_function_privilege(
       'service_role',
       'public.increment_automation_stats(uuid,integer)',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'FAIL: service_role cannot execute increment_automation_stats';
  END IF;

  RAISE NOTICE 'PASS: automation service-role grants are present on owned objects';
END
$$;
