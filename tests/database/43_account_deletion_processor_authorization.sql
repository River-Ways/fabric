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

-- Manual-review requests remain idempotent when the account holder retries.
DO $manual_review$
DECLARE
  v_user_id UUID := '00000000-0000-4000-8000-000000000043';
  v_request_id UUID;
  v_status TEXT;
BEGIN
  INSERT INTO public.account_deletion_requests (user_id, email, status, requested_at)
  VALUES (v_user_id, 'manual-review@example.invalid', 'requested', now() - interval '60 days')
  RETURNING id INTO v_request_id;

  PERFORM * FROM public.claim_account_deletion_requests(25);

  SELECT status INTO v_status
  FROM public.account_deletion_requests
  WHERE id = v_request_id;

  IF v_status <> 'manual_review' THEN
    RAISE EXCEPTION 'manual-review fixture was not routed correctly; got %', v_status;
  END IF;
END;
$manual_review$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"role":"authenticated","sub":"00000000-0000-4000-8000-000000000043"}', true);
DO $idempotency$
DECLARE
  v_result JSONB;
BEGIN
  v_result := public.request_account_deletion('repeat request test');
  IF v_result ->> 'status' <> 'manual_review'
     OR v_result ->> 'already_pending' <> 'true' THEN
    RAISE EXCEPTION 'manual-review retry must return the existing pending request; got %', v_result;
  END IF;

  v_result := public.cancel_account_deletion();
  IF v_result ->> 'status' <> 'cancelled' THEN
    RAISE EXCEPTION 'account holder must be able to cancel a manual-review request; got %', v_result;
  END IF;
END;
$idempotency$;

RESET ROLE;
SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);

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
