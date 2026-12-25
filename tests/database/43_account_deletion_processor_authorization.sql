-- Account-deletion processor authorization regression.
-- SECURITY DEFINER changes current_user to the function owner. Authorization
-- must therefore use the trusted Supabase JWT role claim, not current_user.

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

-- Simulate a valid service_role JWT. The isolated CI queue is expected empty.
SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
SELECT count(*) AS claimed_rows
FROM public.claim_account_deletion_requests(1);

-- The finalize RPC must also accept service_role. A random request ID makes
-- this a harmless no-op while still exercising its authorization guard.
SELECT public.finalize_account_deletion(
  gen_random_uuid(), false, 'CI authorization regression: no matching request'
);

-- Requests from accounts without a resolvable business/retention policy must
-- remain visible for manual review, never disappear from the automated queue.
DO $lifecycle$
DECLARE
  v_request_id UUID;
  v_status TEXT;
BEGIN
  INSERT INTO public.account_deletion_requests (user_id, email, status, requested_at)
  VALUES (gen_random_uuid(), 'orphaned-account@example.invalid', 'requested', now() - interval '60 days')
  RETURNING id INTO v_request_id;

  PERFORM * FROM public.claim_account_deletion_requests(25);

  SELECT status INTO v_status
  FROM public.account_deletion_requests
  WHERE id = v_request_id;

  IF v_status <> 'manual_review' THEN
    RAISE EXCEPTION 'unlinked deletion request must be routed to manual_review; got %', v_status;
  END IF;
END;
$lifecycle$;

-- A stale in_review request without a retention context must also leave the
-- lease state and enter manual review rather than remaining stuck forever.
DO $stale$
DECLARE
  v_request_id UUID;
  v_status TEXT;
BEGIN
  INSERT INTO public.account_deletion_requests (user_id, email, status, requested_at, updated_at)
  VALUES (gen_random_uuid(), 'stale-account@example.invalid', 'in_review', now() - interval '60 days', now() - interval '30 minutes')
  RETURNING id INTO v_request_id;

  PERFORM * FROM public.claim_account_deletion_requests(25);

  SELECT status INTO v_status
  FROM public.account_deletion_requests
  WHERE id = v_request_id;

  IF v_status <> 'manual_review' THEN
    RAISE EXCEPTION 'stale unlinked deletion request must be routed to manual_review; got %', v_status;
  END IF;
END;
$stale$;

-- A service_role database session with a non-service JWT claim must be denied.
SELECT set_config('request.jwt.claims', '{"role":"authenticated"}', true);
DO $denial$
BEGIN
  BEGIN
    PERFORM public.finalize_account_deletion(
      gen_random_uuid(), false, 'CI negative authorization test'
    );
    RAISE EXCEPTION 'non-service JWT role unexpectedly executed finalize RPC';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$denial$;

RESET ROLE;
ROLLBACK;
