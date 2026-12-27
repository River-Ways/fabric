-- Prevent a public signer bearer token from disclosing other signers' PII.
-- The current signer may see their own details. Other signers are reduced to
-- progress-only fields consumed by SignDocument.tsx (order_index, status).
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

  SELECT * INTO v_signer
  FROM public.signature_signers
  WHERE signing_token = p_token
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'not_found');
  END IF;

  SELECT * INTO v_request
  FROM public.signature_requests
  WHERE id = v_signer.request_id
    AND (expires_at IS NULL OR expires_at > now())
    AND status IN ('pending', 'viewed', 'partially_signed', 'signed', 'declined')
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'not_found');
  END IF;

  -- Do not disclose other signers' names, email addresses, identifiers,
  -- timestamps or signature image URLs to the holder of a single signer token.
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'order_index', s.order_index,
        'status', s.status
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
      'signed_at', v_signer.signed_at,
      'signature_image_url', v_signer.signature_image_url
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

-- This is intentionally a public bearer-token entry point; the token itself
-- authorizes only the matching signer and the limited request/progress payload.
REVOKE EXECUTE ON FUNCTION public.get_signature_request_by_token(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_signature_request_by_token(text)
  TO anon, authenticated, service_role;
