\set ON_ERROR_STOP on

-- Self-isolating regression test for public signing-token expiry/state guards.
-- Uses fresh random fixture IDs and bearer tokens, and removes them on success.
-- A raised exception rolls the DO block back, so a failing run cannot leave residue.
DO $test$
DECLARE
  v_org uuid := gen_random_uuid();
  v_biz uuid := gen_random_uuid();
  v_expired_request uuid := gen_random_uuid();
  v_view_request uuid := gen_random_uuid();
  v_decline_request uuid := gen_random_uuid();
  v_terminal_request uuid := gen_random_uuid();
  v_voided_request uuid := gen_random_uuid();
  v_draft_request uuid := gen_random_uuid();
  v_multi_request uuid := gen_random_uuid();
  v_expired_signer uuid := gen_random_uuid();
  v_view_signer uuid := gen_random_uuid();
  v_decline_signer uuid := gen_random_uuid();
  v_terminal_signer uuid := gen_random_uuid();
  v_voided_signer uuid := gen_random_uuid();
  v_draft_signer uuid := gen_random_uuid();
  v_multi_signer_one uuid := gen_random_uuid();
  v_multi_signer_two uuid := gen_random_uuid();
  v_expired_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_view_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_decline_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_terminal_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_voided_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_draft_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_multi_token_one text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_multi_token_two text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_status text;
  v_viewed timestamptz;
  v_result jsonb;
BEGIN
  IF NOT has_function_privilege('anon', 'public.record_signature(text,text,inet,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must retain the public bearer-token record_signature RPC grant';
  END IF;
  IF NOT has_function_privilege('anon', 'public.get_signature_request_by_token(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must retain the public bearer-token signature lookup RPC grant';
  END IF;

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
    (v_voided_request, v_biz, 'Voided request', 'voided.pdf', 'https://example.invalid/voided.pdf', 'voided', now() + interval '1 day'),
    (v_draft_request, v_biz, 'Draft request', 'draft.pdf', 'https://example.invalid/draft.pdf', 'draft', now() + interval '1 day'),
    (v_multi_request, v_biz, 'Multi-signer request', 'multi.pdf', 'https://example.invalid/multi.pdf', 'pending', now() + interval '1 day');

  INSERT INTO public.signature_signers
    (id, request_id, business_id, name, email, status, signing_token)
  VALUES
    (v_expired_signer, v_expired_request, v_biz, 'Expired signer', 'expired-token-guard@example.invalid', 'pending', v_expired_token),
    (v_view_signer, v_view_request, v_biz, 'View signer', 'view-token-guard@example.invalid', 'pending', v_view_token),
    (v_decline_signer, v_decline_request, v_biz, 'Decline signer', 'decline-token-guard@example.invalid', 'pending', v_decline_token),
    (v_terminal_signer, v_terminal_request, v_biz, 'Terminal signer', 'terminal-token-guard@example.invalid', 'pending', v_terminal_token),
    (v_voided_signer, v_voided_request, v_biz, 'Voided signer', 'voided-token-guard@example.invalid', 'pending', v_voided_token),
    (v_draft_signer, v_draft_request, v_biz, 'Draft signer', 'draft-token-guard@example.invalid', 'pending', v_draft_token),
    (v_multi_signer_one, v_multi_request, v_biz, 'Multi signer one', 'multi-one-token-guard@example.invalid', 'pending', v_multi_token_one),
    (v_multi_signer_two, v_multi_request, v_biz, 'Multi signer two', 'multi-two-token-guard@example.invalid', 'pending', v_multi_token_two);

  UPDATE public.signature_signers
  SET order_index = 1, signature_image_url = 'https://example.invalid/multi-one-signature.png'
  WHERE id = v_multi_signer_one;
  UPDATE public.signature_signers
  SET order_index = 2, status = 'signed', signed_at = now(),
      signature_image_url = 'https://example.invalid/multi-two-signature.png'
  WHERE id = v_multi_signer_two;

  -- The public lookup must be callable for real signers but hide expired/draft requests.
  v_result := public.get_signature_request_by_token(v_expired_token);
  IF v_result->>'error' IS DISTINCT FROM 'not_found' THEN
    RAISE EXCEPTION 'expired signature lookup must return not_found: %', v_result;
  END IF;
  v_result := public.get_signature_request_by_token(v_draft_token);
  IF v_result->>'error' IS DISTINCT FROM 'not_found' THEN
    RAISE EXCEPTION 'draft signature lookup must return not_found: %', v_result;
  END IF;
  v_result := public.get_signature_request_by_token(v_voided_token);
  IF v_result->>'error' IS DISTINCT FROM 'not_found' THEN
    RAISE EXCEPTION 'voided signature lookup must return not_found: %', v_result;
  END IF;
  v_result := public.get_signature_request_by_token(v_view_token);
  IF v_result->'request'->>'status' IS DISTINCT FROM 'pending'
     OR v_result->'request'->>'document_url' IS DISTINCT FROM 'https://example.invalid/view.pdf' THEN
    RAISE EXCEPTION 'active public signature lookup did not return the request: %', v_result;
  END IF;
  v_result := public.get_signature_request_by_token(v_terminal_token);
  IF v_result->'request'->>'status' IS DISTINCT FROM 'signed' THEN
    RAISE EXCEPTION 'signed request lookup must preserve terminal status: %', v_result;
  END IF;

  -- One signer's bearer token must not disclose another signer's identity or
  -- signature artifact. The roster is reduced to order/status for progress UI.
  v_result := public.get_signature_request_by_token(v_multi_token_one);
  IF jsonb_array_length(v_result->'all_signers') <> 2 THEN
    RAISE EXCEPTION 'multi-signer progress roster must preserve both signer states: %', v_result;
  END IF;
  IF jsonb_path_exists(v_result, '$.all_signers[*].email')
     OR jsonb_path_exists(v_result, '$.all_signers[*].id')
     OR jsonb_path_exists(v_result, '$.all_signers[*].name')
     OR jsonb_path_exists(v_result, '$.all_signers[*].signed_at')
     OR jsonb_path_exists(v_result, '$.all_signers[*].viewed_at')
     OR jsonb_path_exists(v_result, '$.all_signers[*].signature_image_url') THEN
    RAISE EXCEPTION 'public signer roster disclosed other signers personal data: %', v_result;
  END IF;
  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(v_result->'all_signers') AS signer(value)
    WHERE (SELECT count(*) FROM jsonb_object_keys(signer.value)) <> 2
       OR NOT (signer.value ? 'order_index')
       OR NOT (signer.value ? 'status')
  ) THEN
    RAISE EXCEPTION 'public signer roster must contain only order_index/status: %', v_result;
  END IF;
  IF v_result->'signer'->>'email' IS DISTINCT FROM 'multi-one-token-guard@example.invalid'
     OR position('multi-two-token-guard@example.invalid' IN v_result::text) > 0
     OR position('multi-two-signature.png' IN v_result::text) > 0 THEN
    RAISE EXCEPTION 'signer one token must see only their own details: %', v_result;
  END IF;

  v_result := public.get_signature_request_by_token(v_multi_token_two);
  IF v_result->'signer'->>'email' IS DISTINCT FROM 'multi-two-token-guard@example.invalid'
     OR position('multi-one-token-guard@example.invalid' IN v_result::text) > 0
     OR position('multi-one-signature.png' IN v_result::text) > 0 THEN
    RAISE EXCEPTION 'signer two token must see only their own details: %', v_result;
  END IF;
  IF jsonb_path_exists(v_result, '$.all_signers[*].email')
     OR jsonb_path_exists(v_result, '$.all_signers[*].id')
     OR jsonb_path_exists(v_result, '$.all_signers[*].name')
     OR jsonb_path_exists(v_result, '$.all_signers[*].signed_at')
     OR jsonb_path_exists(v_result, '$.all_signers[*].viewed_at')
     OR jsonb_path_exists(v_result, '$.all_signers[*].signature_image_url') THEN
    RAISE EXCEPTION 'signer two progress roster disclosed other signers personal data: %', v_result;
  END IF;

  -- Expired bearer tokens must not mutate signer or request state.
  PERFORM public.mark_signature_viewed(v_expired_token);
  PERFORM public.decline_signature(v_expired_token);
  v_result := public.record_signature(v_expired_token, 'https://example.invalid/expired-signature.png', NULL, 'test-agent');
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
  PERFORM public.mark_signature_viewed(v_view_token);
  SELECT status, viewed_at INTO v_status, v_viewed
  FROM public.signature_signers WHERE id = v_view_signer;
  IF v_status <> 'viewed' OR v_viewed IS NULL THEN
    RAISE EXCEPTION 'active token did not record view: status %, viewed_at %', v_status, v_viewed;
  END IF;

  -- Active token may decline; both signer and request reach terminal state.
  PERFORM public.decline_signature(v_decline_token);
  SELECT status INTO v_status FROM public.signature_signers WHERE id = v_decline_signer;
  IF v_status <> 'declined' THEN
    RAISE EXCEPTION 'active decline did not update signer: %', v_status;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_decline_request;
  IF v_status <> 'declined' THEN
    RAISE EXCEPTION 'active decline did not update request: %', v_status;
  END IF;

  -- Terminal requests cannot be mutated through stale bearer tokens.
  PERFORM public.mark_signature_viewed(v_terminal_token);
  PERFORM public.decline_signature(v_terminal_token);
  SELECT status, viewed_at INTO v_status, v_viewed
  FROM public.signature_signers WHERE id = v_terminal_signer;
  IF v_status <> 'pending' OR v_viewed IS NOT NULL THEN
    RAISE EXCEPTION 'terminal request mutated signer state: status %, viewed_at %', v_status, v_viewed;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_terminal_request;
  IF v_status <> 'signed' THEN
    RAISE EXCEPTION 'terminal request state changed: %', v_status;
  END IF;

  -- Voided requests are also terminal and must not be mutated by a bearer token.
  PERFORM public.mark_signature_viewed(v_voided_token);
  PERFORM public.decline_signature(v_voided_token);
  v_result := public.record_signature(v_voided_token, 'https://example.invalid/voided-signature.png', NULL, 'test-agent');
  IF v_result->>'error' IS DISTINCT FROM 'invalid_or_expired_request' THEN
    RAISE EXCEPTION 'voided request unexpectedly accepted signature: %', v_result;
  END IF;
  SELECT status INTO v_status FROM public.signature_signers WHERE id = v_voided_signer;
  IF v_status <> 'pending' THEN
    RAISE EXCEPTION 'voided token mutated signer state: %', v_status;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_voided_request;
  IF v_status <> 'voided' THEN
    RAISE EXCEPTION 'voided request state changed: %', v_status;
  END IF;

  -- Draft requests are not actionable, even if a bearer token leaks.
  v_result := public.record_signature(v_draft_token, 'https://example.invalid/signature.png', NULL, 'test-agent');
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

  -- Restore the second signer to pending for the mutation-state journey below.
  UPDATE public.signature_signers
  SET status = 'pending', signed_at = NULL
  WHERE id = v_multi_signer_two;

  -- The status constraint and function must support a real multi-signer journey.
  v_result := public.record_signature(v_multi_token_one, 'https://example.invalid/one.png', NULL, 'test-agent');
  IF v_result->>'ok' <> 'true' THEN
    RAISE EXCEPTION 'first valid signer failed: %', v_result;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_multi_request;
  IF v_status <> 'partially_signed' THEN
    RAISE EXCEPTION 'first signer should transition request to partially_signed, got %', v_status;
  END IF;
  v_result := public.record_signature(v_multi_token_two, 'https://example.invalid/two.png', NULL, 'test-agent');
  IF v_result->>'ok' <> 'true' THEN
    RAISE EXCEPTION 'second valid signer failed: %', v_result;
  END IF;
  SELECT status INTO v_status FROM public.signature_requests WHERE id = v_multi_request;
  IF v_status <> 'signed' THEN
    RAISE EXCEPTION 'last signer should complete request, got %', v_status;
  END IF;

  DELETE FROM public.signature_signers
  WHERE id IN (v_expired_signer, v_view_signer, v_decline_signer, v_terminal_signer, v_voided_signer, v_draft_signer, v_multi_signer_one, v_multi_signer_two);
  DELETE FROM public.signature_requests
  WHERE id IN (v_expired_request, v_view_request, v_decline_request, v_terminal_request, v_voided_request, v_draft_request, v_multi_request);
  DELETE FROM public.businesses WHERE id = v_biz AND name = 'Signature token guard test';
  DELETE FROM public.organizations WHERE id = v_org AND name = 'Signature token guard test';

  RAISE NOTICE 'signature token expiry/state regression PASS';
END
$test$;

SELECT 'SIGNATURE TOKEN EXPIRY/STATE REGRESSION PASS' AS result;
