-- Execute-grant closure for the module integration closeout.
--
-- 998_create_all_missing_tables.sql ends with
--   GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;
-- and sorts AFTER every timestamped migration, so a REVOKE written in
-- 20261222170000_module_integration_closeout.sql cannot hold. This file sorts
-- last, which is the only position where a revoke survives that blanket grant
-- (the pattern established by zz_rpc_role_authorization_closure.sql).
--
-- Internal writers and detectors are service-role only: they take an id or a
-- business id and act on it, so exposing them to `authenticated` would let any
-- browser session drive another tenant's automation run.

DO $do$
DECLARE
  fn TEXT;
  internal_fns CONSTANT TEXT[] := ARRAY[
    'public.handler_global_business_event(uuid)',
    'public.detect_tasks_due_soon(uuid, integer)',
    'public.detect_tasks_due_soon_all()',
    'public.sync_job_project()',
    'public.cancel_project_on_job_delete()'
  ];
  client_fns CONSTANT TEXT[] := ARRAY[
    'public.business_cashflow(uuid, date, date)',
    'public.job_stage_to_project_status(text)',
    'public.automation_trigger_for_event(text)'
  ];
BEGIN
  FOREACH fn IN ARRAY internal_fns LOOP
    BEGIN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', fn);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', fn);
    EXCEPTION WHEN undefined_function THEN NULL;
    END;
  END LOOP;

  FOREACH fn IN ARRAY client_fns LOOP
    BEGIN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', fn);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', fn);
    EXCEPTION WHEN undefined_function THEN NULL;
    END;
  END LOOP;
END
$do$;
