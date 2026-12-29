-- Behavioural checks for service-only SECURITY DEFINER RPCs.
-- Run inside a transaction so a service-role claim cannot leave test mutations.
BEGIN;

DO $test$
DECLARE
  v_random_user uuid := '00000000-0000-0000-0000-000000000099';
BEGIN
  -- Anonymous JWT must be denied by the function body, not merely by grants.
  PERFORM set_config('request.jwt.claims', json_build_object('role', 'anon')::text, false);

  BEGIN
    PERFORM * FROM public.claim_account_deletion_requests(1);
    RAISE EXCEPTION 'anonymous caller claimed account-deletion work';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  BEGIN
    PERFORM public.finalize_account_deletion(
      '00000000-0000-0000-0000-000000000099', false, 'authorization regression test');
    RAISE EXCEPTION 'anonymous caller finalized account deletion';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  BEGIN
    PERFORM public.control_plane_set_riverways_admin(v_random_user, false);
    RAISE EXCEPTION 'anonymous caller reached River Ways platform-admin bridge';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  -- Explicit service_role JWT must pass the function-level guard.
  -- Any data updates from the claim function are rolled back at the end.
  PERFORM set_config(
    'request.jwt.claims', json_build_object('role', 'service_role')::text, false);

  PERFORM * FROM public.claim_account_deletion_requests(1);
  PERFORM public.finalize_account_deletion(
    v_random_user, false, 'authorization regression test');
  PERFORM public.control_plane_set_riverways_admin(v_random_user, false);

  IF NOT has_function_privilege(
      'service_role', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR NOT has_function_privilege(
      'service_role', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR NOT has_function_privilege(
      'service_role', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role lost EXECUTE access to its internal RPCs';
  END IF;
END;
$test$;

ROLLBACK;
