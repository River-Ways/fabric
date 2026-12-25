-- Account-deletion processor authorization regression.
-- The RPCs are SECURITY DEFINER, so current_user inside their bodies is the
-- function owner (normally postgres), not the invoking service_role. The
-- trusted Supabase JWT role claim must be used for caller authorization.

BEGIN;

DO $test$
BEGIN
  IF has_function_privilege('anon',
       'public.claim_account_deletion_requests(integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute claim_account_deletion_requests';
  END IF;
  IF has_function_privilege('authenticated',
       'public.claim_account_deletion_requests(integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must not execute claim_account_deletion_requests';
  END IF;
  IF has_function_privilege('anon',
       'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute finalize_account_deletion';
  END IF;
  IF has_function_privilege('authenticated',
       'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated must not execute finalize_account_deletion';
  END IF;
END;
$test$;

-- Simulate the role claim PostgREST supplies for a service-role JWT.
SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);

-- Must execute successfully even though SECURITY DEFINER changes current_user
-- to the function owner. An empty queue is valid in this isolated test DB.
SELECT count(*) AS claimed_rows
FROM public.claim_account_deletion_requests(1);

RESET ROLE;
ROLLBACK;
