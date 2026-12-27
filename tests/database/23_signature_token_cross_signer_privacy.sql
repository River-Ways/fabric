\\set ON_ERROR_STOP on

-- Regression: one signer's bearer token must not disclose another signer's PII.
DO $test$
DECLARE
  v_org uuid := gen_random_uuid();
  v_business uuid := gen_random_uuid();
  v_request uuid := gen_random_uuid();
  v_signer_one uuid := gen_random_uuid();
  v_signer_two uuid := gen_random_uuid();
  v_token_one text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_token_two text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  v_result jsonb;
BEGIN
  IF NOT has_function_privilege('anon', 'public.get_signature_request_by_token(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'public signer token lookup must remain executable by anon';
  END IF;

  INSERT INTO public.organizations (id, name)
  VALUES (v_org, 'Signer privacy regression')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES (v_business, 'Signer privacy regression', v_org)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.signature_requests
    (id, business_id, title, document_name, document_url, status, expires_at)
  VALUES
    (v_request, v_business, 'Privacy test', 'privacy-test.pdf',
     'https://example.invalid/privacy-test.pdf', 'pending', now() + interval '1 day');

  INSERT INTO public.signature_signers
    (id, request_id, business_id, name, email, order_index, status,
     signing_token, signature_image_url)
  VALUES
    (v_signer_one, v_request, v_business, 'Signer One',
     'signer-one@example.invalid', 1, 'pending', v_token_one,
     'https://example.invalid/signer-one.png'),
    (v_signer_two, v_request, v_business, 'Signer Two',
     'signer-two@example.invalid', 2, 'signed', v_token_two,
     'https://example.invalid/signer-two.png');

  v_result := public.get_signature_request_by_token(v_token_one);

  IF v_result->'signer'->>'email' IS DISTINCT FROM 'signer-one@example.invalid' THEN
    RAISE EXCEPTION 'token holder must receive their own signer details';
  END IF;
  IF position('signer-two@example.invalid' IN v_result::text) > 0
     OR position('signer-two.png' IN v_result::text) > 0
     OR position('Signer Two' IN v_result::text) > 0 THEN
    RAISE EXCEPTION 'signer one token disclosed signer two private data';
  END IF;
  IF jsonb_array_length(v_result->'all_signers') <> 2 THEN
    RAISE EXCEPTION 'progress list must retain both signers';
  END IF;
  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(v_result->'all_signers') AS item(value)
    WHERE jsonb_object_length(item.value) <> 2
       OR NOT (item.value ? 'order_index')
       OR NOT (item.value ? 'status')
       OR item.value ?| ARRAY['id', 'name', 'email', 'signed_at', 'signature_image_url']
  ) THEN
    RAISE EXCEPTION 'all_signers must contain progress-only order_index/status fields';
  END IF;

  v_result := public.get_signature_request_by_token(v_token_two);
  IF v_result->'signer'->>'email' IS DISTINCT FROM 'signer-two@example.invalid' THEN
    RAISE EXCEPTION 'second token holder must receive their own signer details';
  END IF;
  IF position('signer-one@example.invalid' IN v_result::text) > 0
     OR position('signer-one.png' IN v_result::text) > 0
     OR position('Signer One' IN v_result::text) > 0 THEN
    RAISE EXCEPTION 'signer two token disclosed signer one private data';
  END IF;

  DELETE FROM public.signature_signers WHERE request_id = v_request;
  DELETE FROM public.signature_requests WHERE id = v_request;
  DELETE FROM public.businesses WHERE id = v_business;
  DELETE FROM public.organizations WHERE id = v_org;
END;
$test$;
