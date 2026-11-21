-- Internal security-definer helpers must not be directly callable by clients.
-- Their only verified callers are privileged SECURITY DEFINER integrity scans.
-- Run with: psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_internal_rpc_execute_lockdown.sql

BEGIN;

DO $test$
BEGIN
  IF has_function_privilege('anon', 'public.contract_function_status(text,jsonb)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.contract_function_status(text,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: contract_function_status is client-executable';
  END IF;

  IF has_function_privilege('anon', 'public.integrity_dependency_exists(uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.integrity_dependency_exists(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: integrity_dependency_exists is client-executable';
  END IF;

  IF NOT has_function_privilege('postgres', 'public.contract_function_status(text,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: function owner lost contract_function_status execution';
  END IF;

  IF NOT has_function_privilege('postgres', 'public.integrity_dependency_exists(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: function owner lost integrity_dependency_exists execution';
  END IF;
  IF to_regprocedure('public.track_event(text,text,jsonb,text,text)') IS NOT NULL THEN
    IF has_function_privilege('anon','public.track_event(text,text,jsonb,text,text)','EXECUTE')
       OR has_function_privilege('authenticated','public.track_event(text,text,jsonb,text,text)','EXECUTE')
       OR NOT has_function_privilege('service_role','public.track_event(text,text,jsonb,text,text)','EXECUTE') THEN
      RAISE EXCEPTION 'TEST FAIL: unused track_event RPC is exposed to client roles';
    END IF;
  END IF;
  IF has_function_privilege('anon','public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)','EXECUTE')
     OR has_function_privilege('authenticated','public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: security audit writer is exposed to client roles';
  END IF;
  IF has_function_privilege('anon','public.verify_api_key(text,inet)','EXECUTE')
     OR has_function_privilege('authenticated','public.verify_api_key(text,inet)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.verify_api_key(text,inet)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: API-key verification RPC is exposed to client roles';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.run_integrity_scan()'::regprocedure
      AND prosecdef
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.run_integrity_dependency_scan()'::regprocedure
      AND prosecdef
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: privileged SECURITY DEFINER callers are missing';
  END IF;

  IF has_function_privilege('anon', 'public.run_integrity_scan()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.run_integrity_scan()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.run_integrity_dependency_scan()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.run_integrity_dependency_scan()', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: an integrity scan caller is directly client-executable';
  END IF;
END
$test$;

ROLLBACK;
