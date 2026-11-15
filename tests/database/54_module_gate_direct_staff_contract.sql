-- Operational module gates must not treat organization visibility as
-- direct membership. The no-JWT control represents a caller without a direct
-- staff identity; both single and batch RPCs must fail closed.
DO $test$
DECLARE
  v_access record;
  v_definition text;
BEGIN
  SELECT * INTO v_access
  FROM public.can_access_module(
    'e9000000-0000-9000-8000-000000000001'::uuid,
    'crm'
  );

  IF COALESCE(v_access.can_access, true)
     OR COALESCE(v_access.entitled, true)
     OR COALESCE(v_access.ready, true) THEN
    RAISE EXCEPTION 'TEST FAIL: module gate exposed access without an authenticated direct staff identity';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.list_accessible_modules(
      'e9000000-0000-9000-8000-000000000001'::uuid
    )
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: batch module gate returned modules without a direct staff identity';
  END IF;

  SELECT pg_get_functiondef('public.can_access_module(uuid,text)'::regprocedure)
    INTO v_definition;
  IF position('AUTH.UID()' IN upper(v_definition)) = 0
     OR position('V_MEMBERSHIP_COUNT <> 1' IN upper(v_definition)) = 0
     OR position('COALESCE(S.ACTIVE, TRUE)' IN upper(v_definition)) = 0
     OR position('COALESCE(S.IS_ACTIVE, TRUE)' IN upper(v_definition)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: single-module RPC lacks the direct active membership contract';
  END IF;

  IF has_function_privilege('anon', 'public.can_access_module(uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.list_accessible_modules(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous role can execute module access RPCs';
  END IF;

  RAISE NOTICE 'PASS: module access requires a direct active staff identity and authenticated execution';
END
$test$;
