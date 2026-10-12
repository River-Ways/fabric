\set ON_ERROR_STOP on

-- Self-isolating regression test for public signing-token expiry/state guards.
-- Uses deterministic fixtures and removes them on success. A raised exception
-- rolls the DO block back, so a failing run cannot leave green-looking residue.
DO $test$
DECLARE
  v_org uuid := 'ab000000-0000-4000-8000-000000000001';
  v_biz uuid := 'ab000000-0000-4000-8000-000000000002';
  v_expired_request uuid := 'ab000000-0000-4000-8000-000000000011';
  v_view_request uuid := 'ab000000-0000-4000-8000-000000000012';
  v_decline_request uuid := 'ab000000-0000-4000-8000-000000000013';
  v_terminal_request uuid := 'ab000000-0000-4000-8000-000000000014';
  v_draft_request uuid := 'ab000000-0000-4000-8000-000000000015';
  v_multi_request uuid := 'ab000000-0000-4000-8000-000000000016';
  v_expired_signer uuid := 'ab000000-0000-4000-8000-000000000021';
  v_view_signer uuid := 'ab000000-0000-4000-8000-000000000022';
  v_decline_signer uuid := 'ab000000-0000-4000-8000-000000000023';
  v_terminal_signer uuid := 'ab000000-0000-4000-8000-000000000024';
  v_draft_signer uuid := 'ab000000-0000-4000-8000-000000000025';
  v_multi_signer_one uuid := 'ab000000-0000-4000-8000-000000000026';
  v_multi_signer_two uuid := 'ab000000-0000-4000-8000-000000000027';
  v_status text;
  v_viewed timestamptz;
  v_result jsonb;
BEGIN
  IF NOT has_function_privilege('anon', 'public.record_signature(text,text,inet,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must retain the public bearer-token record_signature RPC grant';
  END IF;

  DELETE FROM public.signature_signers
  WHERE id IN (v_expired_signer, v_view_signer, v_decline_signer, v_terminal_signer, v_draft_signer, v_multi_signer_one, v_multi_signer_two);
  DELETE FROM public.signature_requests
  WHERE id IN (v_expired_request, v_view_request, v_decline_request, v_terminal_request, v_draft_request, v_multi_request);

  INSERT INTO public.organizations (id, name)
  VALUES (v_org, 'Signature token guard test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES (v_biz, 'Signature token guard test', v_org)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.signature_requests
    (id, business_id, title, document_name, document_url, status, expires_at)
  VALUES
    (v_expired_request, v_biz, 'Expired request', 'expired.pdf', 'https://example.invalid/expired.pdf', 'pending', now() - interval '1 day'),
    (v_view_request, v_biz, 'Active view request', 'view.pdf', 'https://example.invalid/view.pdf', 'pending', now() + interval '1 day'),
    (v_decline_request, v_biz, 'Active decline request', 'decline.pdf', 'https://example.invalid/decline.pdf', 'pending', now() + interval '1 day'),
    (v_terminal_request, v_biz, 'Terminal request', 'terminal.pdf', 'https://example.invalid/terminal.pdf', 'signed', now() + interval '1 day'),
    (v_draft_request, v_biz, 'Draft request', 'draft.pdf', 'https://example.invalid/draft.pdf', 'draft', now() + interval '1 day'),
    (v_multi_request, v_biz, 'Multi-signer request', 'multi.pdf', 'https://example.invalid/multi.pdf', 'pending', now() + interval '1 day');

  INSERT INTO public.signature_signers
    (id, request_id, business_id, name, email, status, signing_token)
  VALUES
    (v_expired_signer, v_expired_request, v_biz, 'Expired signer', 'expired-token-guard@example.invalid', 'pending', repeat('a', 64)),
    (v_view_signer, v_view_request, v_biz, 'View signer', 'view-token-guard@example.invalid', 'pending', repeat('b', 64)),
    (v_decline_signer, v_decline_request, v_biz, 'Decline signer', 'decline-token-guard@example.invalid', 'pending', repeat('c', 64)),
    (v_terminal_signer, v_terminal_request, v_biz, 'Terminal signer', 'terminal-token-guard@example.invalid', 'pending', repeat('d', 64)),
    (v_draft_signer, v_draft_request, v_biz, 'Draft signer', 'draft-token-guard@example.invalid', 'pending', repeat('e', 64)),
    (v_multi_signer_one, v_multi_request, v_biz, 'Multi signer one', 'multi-one-token-guard@example.invalid', 'pending', repeat('f', 64)),
    (v_multi_signer_two, v_multi_request, v_biz, 'Multi signer two', 'multi-two-token-guard@example.invalid', 'pending', repeat('g', 64));

  -- Expired bearer tokens must not mutate signer or request state.
  PERFORM public.mark_signature_viewed(repeat('a', 64));
  PERFORM public.decline_signature(repeat('a', 64));
  v_result := public.record_signature(repeat('a', 64), 'https://example.invalid/expired-signature.png', NULL, 'test-agent');
  IF v_result->>'error' <> 'invalid_or_expired_request' THEN
    RAISE EXCEPTION 'expired request unexpectedly accepted signature: %', v_result;
  END IF;
  SELECT status, viewed_at INTO v_status, v_viewed
  FROM public.signature_signers WHERE id = v_expired_signer;
  IF v_status <> 'pending' OR v_viewed IS NOT NULL THEN
    RAISE EXCEPTION 'expired token mutated signer state: status %, viewed_at %', v_status, v_viewed;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_expired_request;
  IF v_status <> 'pending' THEN
    RAISE EXCEPTION 'expired token mutated request state: %', v_status;
  END IF;

  -- Active token may mark the signer viewed, but only once.
  PERFORM public.mark_signature_viewed(repeat('b', 64));
  SELECT status, viewed_at INTO v_status, v_viewed
  FROM public.signature_signers WHERE id = v_view_signer;
  IF v_status <> 'viewed' OR v_viewed IS NULL THEN
    RAISE EXCEPTION 'active token did not record view: status %, viewed_at %', v_status, v_viewed;
  END IF;

  -- Active token may decline; both signer and request reach terminal state.
  PERFORM public.decline_signature(repeat('c', 64));
  SELECT status INTO v_status FROM public.signature_signers WHERE id = v_decline_signer;
  IF v_status <> 'declined' THEN
    RAISE EXCEPTION 'active decline did not update signer: %', v_status;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_decline_request;
  IF v_status <> 'declined' THEN
    RAISE EXCEPTION 'active decline did not update request: %', v_status;
  END IF;

  -- Terminal requests cannot be mutated through stale bearer tokens.
  PERFORM public.mark_signature_viewed(repeat('d', 64));
  PERFORM public.decline_signature(repeat('d', 64));
  SELECT status, viewed_at INTO v_status, v_viewed
  FROM public.signature_signers WHERE id = v_terminal_signer;
  IF v_status <> 'pending' OR v_viewed IS NOT NULL THEN
    RAISE EXCEPTION 'terminal request mutated signer state: status %, viewed_at %', v_status, v_viewed;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_terminal_request;
  IF v_status <> 'signed' THEN
    RAISE EXCEPTION 'terminal request state changed: %', v_status;
  END IF;

  -- Draft requests are not actionable, even if a bearer token leaks.
  v_result := public.record_signature(repeat('e', 64), 'https://example.invalid/signature.png', NULL, 'test-agent');
  IF v_result->>'error' <> 'invalid_or_expired_request' THEN
    RAISE EXCEPTION 'draft request unexpectedly accepted signature: %', v_result;
  END IF;
  SELECT status INTO v_status FROM public.signature_signers WHERE id = v_draft_signer;
  IF v_status <> 'pending' THEN
    RAISE EXCEPTION 'draft token mutated signer state: %', v_status;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_draft_request;
  IF v_status <> 'draft' THEN
    RAISE EXCEPTION 'draft request state changed: %', v_status;
  END IF;

  -- The status constraint and function must support a real multi-signer journey.
  v_result := public.record_signature(repeat('f', 64), 'https://example.invalid/one.png', NULL, 'test-agent');
  IF v_result->>'ok' <> 'true' THEN
    RAISE EXCEPTION 'first valid signer failed: %', v_result;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_multi_request;
  IF v_status <> 'partially_signed' THEN
    RAISE EXCEPTION 'first signer should transition request to partially_signed, got %', v_status;
  END IF;
  v_result := public.record_signature(repeat('g', 64), 'https://example.invalid/two.png', NULL, 'test-agent');
  IF v_result->>'ok' <> 'true' THEN
    RAISE EXCEPTION 'second valid signer failed: %', v_result;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_multi_request;
  IF v_status <> 'signed' THEN
    RAISE EXCEPTION 'last signer should complete request, got %', v_status;
  END IF;

  DELETE FROM public.signature_signers
  WHERE id IN (v_expired_signer, v_view_signer, v_decline_signer, v_terminal_signer, v_draft_signer, v_multi_signer_one, v_multi_signer_two);
  DELETE FROM public.signature_requests
  WHERE id IN (v_expired_request, v_view_request, v_decline_request, v_terminal_request, v_draft_request, v_multi_request);
  DELETE FROM public.businesses WHERE id = v_biz AND name = 'Signature token guard test';
  DELETE FROM public.organizations WHERE id = v_org AND name = 'Signature token guard test';

  RAISE NOTICE 'signature token expiry/state regression PASS';
END
$test$;

SELECT 'SIGNATURE TOKEN EXPIRY/STATE REGRESSION PASS' AS result;
