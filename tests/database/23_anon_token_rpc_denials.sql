-- Anonymous bearer-RPC negative tests.
-- These checks use deliberately short, invalid tokens and run as anon in a
-- disposable CI database. The transaction is rolled back after assertions.

BEGIN;
SET LOCAL ROLE anon;

DO $test$
DECLARE
  v_id uuid;
  v_payload jsonb;
  v_accepted boolean;
BEGIN
  v_id := public.accept_portal_invitation('x');
  IF v_id IS NOT NULL THEN
    RAISE EXCEPTION 'invalid portal invitation token unexpectedly accepted';
  END IF;

  PERFORM public.decline_signature('x');
  PERFORM public.mark_signature_viewed('x');

  v_payload := public.get_quote_by_token('x');
  IF v_payload IS NOT NULL THEN
    RAISE EXCEPTION 'invalid quote token unexpectedly returned data';
  END IF;

  v_payload := public.get_signature_request_by_token('x');
  IF v_payload->>'error' IS DISTINCT FROM 'not_found' THEN
    RAISE EXCEPTION 'invalid signature token did not return not_found';
  END IF;

  v_payload := public.record_signature(
    'x',
    'https://example.invalid/signature.png',
    NULL,
    NULL
  );
  IF v_payload->>'error' IS DISTINCT FROM 'invalid_or_already_signed' THEN
    RAISE EXCEPTION 'invalid signature token did not fail closed';
  END IF;

  v_accepted := public.respond_to_quote('x', true);
  IF v_accepted IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'invalid quote response token unexpectedly accepted';
  END IF;
END;
$test$;

ROLLBACK;
