-- A signing token identifies one signer. It must not reveal other signers'
-- email addresses or their stored signature artifacts.
CREATE OR REPLACE FUNCTION public.get_signature_request_by_token(p_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_signer record;
  v_request record;
  v_signers jsonb;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN jsonb_build_object('error', 'not_found');
  END IF;

  SELECT *
    INTO v_signer
  FROM public.signature_signers
  WHERE signing_token = btrim(p_token)
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'not_found');
  END IF;

  SELECT *
    INTO v_request
  FROM public.signature_requests
  WHERE id = v_signer.request_id
    AND (expires_at IS NULL OR expires_at > now())
    AND status IN ('pending', 'viewed', 'partially_signed', 'signed', 'declined')
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'not_found');
  END IF;

  -- Progress needs names, order and status only. Email addresses and signature
  -- image locations belonging to other people are not needed by the UI.
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', s.id,
        'name', s.name,
        'order_index', s.order_index,
        'status', s.status,
        'signed_at', s.signed_at
      )
      ORDER BY s.order_index
    ),
    '[]'::jsonb
  )
  INTO v_signers
  FROM public.signature_signers AS s
  WHERE s.request_id = v_signer.request_id;

  RETURN jsonb_build_object(
    'signer', jsonb_build_object(
      'id', v_signer.id,
      'name', v_signer.name,
      'email', v_signer.email,
      'order_index', v_signer.order_index,
      'status', v_signer.status,
      'viewed_at', v_signer.viewed_at,
      'signed_at', v_signer.signed_at
    ),
    'request', jsonb_build_object(
      'id', v_request.id,
      'title', v_request.title,
      'description', v_request.description,
      'document_name', v_request.document_name,
      'document_url', v_request.document_url,
      'status', v_request.status,
      'message', v_request.message,
      'expires_at', v_request.expires_at,
      'created_at', v_request.created_at
    ),
    'all_signers', v_signers
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_signature_request_by_token(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_signature_request_by_token(text) TO anon, authenticated, service_role;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef('public.get_signature_request_by_token(text)'::regprocedure)
    INTO v_definition;

  IF v_definition ILIKE '%''email'', s.email%' THEN
    RAISE EXCEPTION 'other signer email addresses must not be included in the token response';
  END IF;
  IF v_definition ILIKE '%''signature_image_url'', v_signer.signature_image_url%' THEN
    RAISE EXCEPTION 'signature image storage locations must not be exposed by the token response';
  END IF;
  IF NOT has_function_privilege('anon', 'public.get_signature_request_by_token(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous token-based signing lookup grant must remain available';
  END IF;
END
$verify$;

NOTIFY pgrst, 'reload schema';
