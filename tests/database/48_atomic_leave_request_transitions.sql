-- Security and atomicity contract for leave approval/rejection RPCs.
BEGIN;
SELECT plan(20);

SELECT ok(
  to_regprocedure('public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)') IS NOT NULL,
  'atomic leave submission RPC exists'
);
SELECT ok(
  has_function_privilege('authenticated', 'public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)', 'EXECUTE')
  AND NOT has_function_privilege('anon', 'public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)', 'EXECUTE'),
  'leave submission is authenticated-only'
);
SELECT ok(
  position('ON CONFLICT' IN upper(pg_get_functiondef('public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)'::regprocedure))) > 0
  AND position('LEAVE_REQUESTS' IN upper(pg_get_functiondef('public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)'::regprocedure))) > 0
  AND position('LEAVE_BALANCES' IN upper(pg_get_functiondef('public.submit_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)'::regprocedure))) > 0,
  'submission inserts the request and reserves annual balance in one transaction'
);

SELECT ok(
  to_regprocedure('public.approve_leave_request(uuid,uuid,text)') IS NOT NULL,
  'atomic leave approval RPC exists'
);
SELECT ok(
  to_regprocedure('public.reject_leave_request(uuid,uuid,text)') IS NOT NULL,
  'atomic leave rejection RPC exists'
);

SELECT ok(
  (SELECT prosecdef FROM pg_proc WHERE oid = 'public.approve_leave_request(uuid,uuid,text)'::regprocedure),
  'leave approval runs with SECURITY DEFINER'
);
SELECT ok(
  (SELECT prosecdef FROM pg_proc WHERE oid = 'public.reject_leave_request(uuid,uuid,text)'::regprocedure),
  'leave rejection runs with SECURITY DEFINER'
);

SELECT ok(
  has_function_privilege('authenticated', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE'),
  'authenticated callers can execute leave approval'
);
SELECT ok(
  has_function_privilege('authenticated', 'public.reject_leave_request(uuid,uuid,text)', 'EXECUTE'),
  'authenticated callers can execute leave rejection'
);
SELECT ok(
  NOT has_function_privilege('anon', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE'),
  'anonymous callers cannot execute leave approval'
);
SELECT ok(
  NOT has_function_privilege('anon', 'public.reject_leave_request(uuid,uuid,text)', 'EXECUTE'),
  'anonymous callers cannot execute leave rejection'
);
SELECT ok(
  NOT has_function_privilege('authenticated', 'public.update_leave_balance(uuid,uuid,numeric,text)', 'EXECUTE'),
  'legacy unrestricted balance RPC is no longer executable by authenticated callers'
);
SELECT ok(
  position('DEPRECATED RPC' IN upper(pg_get_functiondef('public.update_leave_balance(uuid,uuid,numeric,text)'::regprocedure))) > 0
  AND position('AUTH.UID()' IN upper(pg_get_functiondef('public.update_leave_balance(uuid,uuid,numeric,text)'::regprocedure))) > 0,
  'legacy balance RPC fails closed instead of mutating balances'
);

SELECT ok(
  position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('V_ACTOR_COUNT <> 1' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0,
  'approval requires a unique active actor membership in the target business'
);
SELECT ok(
  position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('V_ACTOR_COUNT <> 1' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0,
  'rejection requires a unique active actor membership in the target business'
);
SELECT ok(
  position('FOR UPDATE' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('FOR UPDATE' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('LEAVE_BALANCES' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('LEAVE_BALANCES' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0,
  'both transitions lock and update the matching leave balance in the same transaction'
);

SELECT ok(
  position('P_APPROVED_BY IS DISTINCT FROM V_ACTOR.ID' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('OWNER' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('MANAGER' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0,
  'approval actor id and privileged role must match the authenticated membership'
);

SELECT ok(
  position('REQUESTER.BUSINESS_ID = V_BUSINESS_ID' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('LT.BUSINESS_ID = V_BUSINESS_ID' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0,
  'approval verifies both requester and leave type belong to the request business'
);

SELECT ok(
  position('EXTRACT(YEAR FROM V_REQUEST.START_DATE)' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('LB.YEAR = V_YEAR' IN upper(pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure))) > 0,
  'approval adjusts the balance for the leave request year, not the current year'
);

SELECT ok(
  position('NULLIF(BTRIM(P_REJECTION_REASON)' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0
  AND position('REQUESTER.BUSINESS_ID = V_BUSINESS_ID' IN upper(pg_get_functiondef('public.reject_leave_request(uuid,uuid,text)'::regprocedure))) > 0,
  'rejection requires a non-empty reason and same-business requester'
);

SELECT * FROM finish();
ROLLBACK;
