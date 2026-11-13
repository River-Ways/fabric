-- Leave lifecycle privilege boundary regression.
BEGIN;

DO $test$
DECLARE
  v_legacy oid := to_regprocedure('public.approve_leave_request(uuid,uuid,text)');
  v_transition oid := to_regprocedure('public.transition_leave_request(uuid,text,text)');
  v_balance_mutator oid := to_regprocedure('public.update_leave_balance(uuid,uuid,numeric,text)');
  v_direct_write_policies integer;
BEGIN
  IF v_legacy IS NOT NULL AND (
    has_function_privilege('authenticated', v_legacy, 'EXECUTE')
    OR has_function_privilege('anon', v_legacy, 'EXECUTE')
    OR has_function_privilege('service_role', v_legacy, 'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'FAIL: legacy non-atomic approve_leave_request remains executable';
  END IF;

  IF v_transition IS NULL
     OR NOT has_function_privilege('authenticated', v_transition, 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated atomic leave transition RPC is unavailable';
  END IF;

  IF v_balance_mutator IS NOT NULL AND (
    has_function_privilege('authenticated', v_balance_mutator, 'EXECUTE')
    OR has_function_privilege('anon', v_balance_mutator, 'EXECUTE')
    OR has_function_privilege('service_role', v_balance_mutator, 'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'FAIL: legacy unrestricted update_leave_balance remains executable';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'leave_requests'
      AND policyname = 'Leave requests same business'
  ) THEN
    RAISE EXCEPTION 'FAIL: legacy business-wide leave write policy remains';
  END IF;

  SELECT count(*) INTO v_direct_write_policies
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename IN ('leave_requests', 'leave_balances')
    AND cmd IN ('ALL', 'INSERT', 'UPDATE', 'DELETE')
    AND 'authenticated' = ANY(roles);

  IF v_direct_write_policies <> 0 THEN
    RAISE EXCEPTION 'FAIL: direct authenticated leave/balance write policies remain (%)', v_direct_write_policies;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'leave_requests'
      AND policyname = 'leave_requests_select_managers'
      AND cmd = 'SELECT'
  ) THEN
    RAISE EXCEPTION 'FAIL: business managers cannot read team leave requests';
  END IF;

  RAISE NOTICE 'PASS: legacy approval RPC revoked; atomic transition is the sole API write path';
END
$test$;

ROLLBACK;
