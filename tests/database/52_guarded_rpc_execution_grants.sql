-- Regression: platform health writes are service-role only; discovery seeding
-- is authenticated-only and protected by its in-function business-membership guard.
\set ON_ERROR_STOP on

DO $test$
BEGIN
  IF NOT has_function_privilege('service_role',
      'public.record_integration_check(text,text,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: service_role cannot execute record_integration_check';
  END IF;
  IF has_function_privilege('authenticated',
      'public.record_integration_check(text,text,text,integer)', 'EXECUTE')
     OR has_function_privilege('anon',
      'public.record_integration_check(text,text,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: record_integration_check is exposed to a client role';
  END IF;

  IF NOT has_function_privilege('authenticated',
      'public.seed_discovery_defaults(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated cannot execute seed_discovery_defaults';
  END IF;
  IF has_function_privilege('anon',
      'public.seed_discovery_defaults(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute seed_discovery_defaults';
  END IF;

  RAISE NOTICE 'PASS: guarded RPC execution grants are correctly scoped';
END
$test$;
