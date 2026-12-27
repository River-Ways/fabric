-- Minimise personal data disclosed by the public signer bearer-token lookup.
-- Each token holder may see their own signer details and the document they are
-- authorised to sign. Other signers are represented only by order and status.
CREATE OR REPLACE FUNCTION public.get_signature_request_by_token(p_token text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_signer record;
  v_request record;
  v_signers jsonb;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN jsonb_build_object('error', 'not_found');
  END IF;

  SELECT s.id, s.request_id, s.name, s.email, s.order_index, s.status,
         s.viewed_at, s.signed_at, s.signature_image_url
    INTO v_signer
  FROM public.signature_signers AS s
  WHERE s.signing_token = p_token
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'not_found');
  END IF;

  SELECT r.id, r.title, r.description, r.document_name, r.document_url,
         r.status, r.message, r.expires_at, r.created_at
    INTO v_request
  FROM public.signature_requests AS r
  WHERE r.id = v_signer.request_id
    AND (r.expires_at IS NULL OR r.expires_at > now())
    AND r.status IN ('pending', 'viewed', 'partially_signed', 'signed', 'declined')
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'not_found');
  END IF;

  -- Do not disclose other signers' names, email addresses, IDs, or signature
  -- image URLs. The UI only needs order and status to show remaining count.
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

REVOKE ALL ON FUNCTION public.get_signature_request_by_token(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_signature_request_by_token(text) TO anon, authenticated, service_role;
