-- Security and atomicity contract for leave approval/rejection RPCs.
-- Uses plain PL/pgSQL assertions so the migration gate does not depend on pgTAP.

BEGIN;
DO $leave_contract$
BEGIN
  IF NOT (to_regprocedure('public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)') IS NOT NULL) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'atomic leave submission RPC exists';
  END IF;

  IF NOT (has_function_privilege('authenticated', 'public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)', 'EXECUTE')) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'leave submission is authenticated-only';
  END IF;

  IF NOT (position('ON CONFLICT' IN upper(pg_get_functiondef('public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)'::regprocedure))) > 0
  AND position('LEAVE_REQUESTS' IN upper(pg_get_functiondef('public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)'::regprocedure))) > 0
  AND position('LEAVE_BALANCES' IN upper(pg_get_functiondef('public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)'::regprocedure))) > 0) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'submission inserts the request and reserves annual balance in one transaction';
  END IF;

  IF NOT (to_regprocedure('public.approve_leave_request(uuid,uuid,text)') IS NOT NULL) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'atomic leave approval RPC exists';
  END IF;

  IF NOT (to_regprocedure('public.reject_leave_request(uuid,uuid,text)') IS NOT NULL) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'atomic leave rejection RPC exists';
  END IF;

  IF NOT ((SELECT prosecdef FROM pg_proc WHERE oid = 'public.approve_leave_request(uuid,uuid,text)'::regprocedure)) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'leave approval runs with SECURITY DEFINER';
  END IF;

  IF NOT ((SELECT prosecdef FROM pg_proc WHERE oid = 'public.reject_leave_request(uuid,uuid,text)'::regprocedure)) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'leave rejection runs with SECURITY DEFINER';
  END IF;

  IF NOT (has_function_privilege('authenticated', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE')) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'authenticated callers can execute leave approval';
  END IF;

  IF NOT (has_function_privilege('authenticated', 'public.reject_leave_request(uuid,uuid,text)', 'EXECUTE')) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'authenticated callers can execute leave rejection';
  END IF;

  IF NOT (NOT has_function_privilege('anon', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE')) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'anonymous callers cannot execute leave approval';
  END IF;

  IF NOT (NOT has_function_privilege('anon', 'public.reject_leave_request(uuid,uuid,text)', 'EXECUTE')) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'anonymous callers cannot execute leave rejection';
  END IF;

  IF NOT (NOT has_function_privilege('authenticated', 'public.update_leave_balance(uuid,uuid,numeric,text)', 'EXECUTE')) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'legacy unrestricted balance RPC is no longer executable by authenticated callers';
  END IF;

  IF NOT (position('DEPRECATED RPC' IN upper(pg_get_functiondef('public.update_leave_balance(uuid,uuid,numeric,text)'::regprocedure))) > 0
  AND position('AUTH.UID()' IN upper(pg_get_functiondef('public.update_leave_balance(uuid,uuid,numeric,text)'::regprocedure))) > 0) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'legacy balance RPC fails closed instead of mutating balances';
  END IF;

  IF NOT (position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('V_ACTOR_COUNT <> 1' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'approval requires a unique active actor membership in the target business';
  END IF;

  IF NOT (position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('V_ACTOR_COUNT <> 1' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'rejection requires a unique active actor membership in the target business';
  END IF;

  IF NOT (position('FOR UPDATE' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('FOR UPDATE' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('LEAVE_BALANCES' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('LEAVE_BALANCES' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'both transitions lock and update the matching leave balance in the same transaction';
  END IF;

  IF NOT (position('P_APPROVED_BY IS DISTINCT FROM V_ACTOR.ID' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('OWNER' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('MANAGER' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'approval actor id and privileged role must match the authenticated membership';
  END IF;

  IF NOT (position('REQUESTER.BUSINESS_ID = V_BUSINESS_ID' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('LT.BUSINESS_ID = V_BUSINESS_ID' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'approval verifies both requester and leave type belong to the request business';
  END IF;

  IF NOT (position('EXTRACT(YEAR FROM V_REQUEST.START_DATE)' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('LB.YEAR = V_YEAR' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'approval adjusts the balance for the leave request year, not the current year';
  END IF;

  IF NOT (position('NULLIF(BTRIM(P_REJECTION_REASON)' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('REQUESTER.BUSINESS_ID = V_BUSINESS_ID' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0) THEN
    RAISE EXCEPTION 'TEST FAIL: ' || 'rejection requires a non-empty reason and same-business requester';
  END IF;
  RAISE NOTICE 'PASS: all 20 atomic leave lifecycle contract assertions';
END;
$leave_contract$;
ROLLBACK;
