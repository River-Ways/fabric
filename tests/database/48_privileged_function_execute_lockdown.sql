\set ON_ERROR_STOP on
BEGIN;

DO $$
DECLARE
  v_function record;
  v_trigger_count integer := 0;
BEGIN
  IF has_function_privilege('anon', 'public.run_operational_intelligence_escalations()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.run_operational_intelligence_escalations()', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.run_operational_intelligence_escalations()', 'EXECUTE') THEN
    RAISE EXCEPTION 'Operational escalation runner must be service_role-only; cron remains postgres-owned';
  END IF;

  FOR v_function IN
    SELECT p.oid, p.oid::regprocedure::text AS signature
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prorettype = 'trigger'::regtype
  LOOP
    v_trigger_count := v_trigger_count + 1;
    IF has_function_privilege('anon', v_function.oid, 'EXECUTE')
       OR has_function_privilege('authenticated', v_function.oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'Client role can execute trigger function %', v_function.signature;
    END IF;
  END LOOP;

  IF v_trigger_count = 0 THEN
    RAISE EXCEPTION 'Expected public trigger functions to validate';
  END IF;
END;
$$;

ROLLBACK;
