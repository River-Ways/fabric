-- Operator review queue is Riverways-admin gated and cannot falsely complete a request.
BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('abababab-abab-abab-abab-abababababab', 'privacy-operator@avenize.test'),
    ('cdcdcdcd-cdcd-cdcd-cdcd-cdcdcdcdcdcd', 'deletion-requester@avenize.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.riverways_admins (email, added_by)
  VALUES ('privacy-operator@avenize.test', 'database-test')
  ON CONFLICT (email) DO NOTHING;
END
$fixture$;

-- A regular account can request deletion but cannot inspect the operator queue.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('cdcdcdcd-cdcd-cdcd-cdcd-cdcdcdcdcdcd');

DO $request$
DECLARE
  v_request JSONB;
  v_queue JSONB;
  v_review JSONB;
BEGIN
  v_request := public.request_account_deletion('operator queue regression');
  IF v_request->>'status' <> 'requested' THEN
    RAISE EXCEPTION 'requester did not receive requested status: %', v_request;
  END IF;

  v_queue := public.riverways_account_deletion_queue(NULL, 100);
  IF v_queue->>'authorized' <> 'false'
     OR v_queue->'requests' <> '[]'::JSONB THEN
    RAISE EXCEPTION 'non-admin must receive no deletion queue payload: %', v_queue;
  END IF;

  v_review := public.riverways_review_account_deletion_request(
    (v_request->>'request_id')::UUID,
    'in_review',
    'should not be accepted from a customer'
  );
  IF v_review->>'authorized' <> 'false' OR v_review->>'ok' <> 'false' THEN
    RAISE EXCEPTION 'non-admin must not review deletion requests: %', v_review;
  END IF;
END
$request$;

-- The allowlisted operator can inspect and transition the request to in_review.
SELECT tests.set_user('abababab-abab-abab-abab-abababababab');

DO $operator$
DECLARE
  v_queue JSONB;
  v_request_id UUID;
  v_review JSONB;
  v_invalid JSONB;
  v_request_row JSONB;
BEGIN
  v_queue := public.riverways_account_deletion_queue(NULL, 100);
  IF v_queue->>'authorized' <> 'true' THEN
    RAISE EXCEPTION 'allowlisted operator must be authorized: %', v_queue;
  END IF;
  IF jsonb_array_length(v_queue->'requests') <> 1 THEN
    RAISE EXCEPTION 'operator queue should contain exactly the test request: %', v_queue;
  END IF;

  v_request_id := (v_queue->'requests'->0->>'id')::UUID;
  v_review := public.riverways_review_account_deletion_request(
    v_request_id,
    'in_review',
    'Your request is being reviewed by the privacy team.'
  );
  IF v_review->>'ok' <> 'true' OR v_review->>'status' <> 'in_review' THEN
    RAISE EXCEPTION 'operator should be able to start review: %', v_review;
  END IF;

  v_queue := public.riverways_account_deletion_queue('in_review', 100);
  v_request_row := v_queue->'requests'->0;
  IF v_request_row->>'status' <> 'in_review'
     OR v_request_row->>'reviewed_by' <> 'abababab-abab-abab-abab-abababababab'
     OR v_request_row->>'reviewed_at' IS NULL THEN
    RAISE EXCEPTION 'review transition must persist operator identity and timestamp: %', v_request_row;
  END IF;

  v_invalid := public.riverways_review_account_deletion_request(
    v_request_id,
    'completed',
    'Must not be completed by the review-only RPC'
  );
  IF v_invalid->>'ok' <> 'false' OR v_invalid->>'code' <> 'invalid_decision' THEN
    RAISE EXCEPTION 'review RPC must never mark a request completed: %', v_invalid;
  END IF;

  v_review := public.riverways_review_account_deletion_request(
    v_request_id,
    'rejected',
    'The request cannot proceed until the account holder resolves the stated ownership issue.'
  );
  IF v_review->>'ok' <> 'true' OR v_review->>'status' <> 'rejected' THEN
    RAISE EXCEPTION 'operator should be able to reject with a user-safe note: %', v_review;
  END IF;
END
$operator$;

-- The requester can read the user-safe resolution but cannot mutate the status.
SELECT tests.set_user('cdcdcdcd-cdcd-cdcd-cdcd-cdcdcdcdcdcd');
DO $requester_read$
DECLARE v_row public.account_deletion_requests;
BEGIN
  SELECT * INTO v_row
  FROM public.account_deletion_requests
  WHERE user_id = 'cdcdcdcd-cdcd-cdcd-cdcd-cdcdcdcdcdcd';
  IF v_row.status <> 'rejected' OR v_row.resolution_note IS NULL THEN
    RAISE EXCEPTION 'requester must be able to read status and safe resolution note: %', row_to_json(v_row);
  END IF;
END
$requester_read$;

RESET ROLE;
ROLLBACK;
