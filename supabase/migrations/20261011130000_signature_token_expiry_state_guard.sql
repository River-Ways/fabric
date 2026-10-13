-- Close the public signing-token expiry/state gap identified in the live
-- SECURITY DEFINER review. Token possession does not override request expiry or
-- terminal request state. Keep the public token contract, but enforce these
-- invariants inside PostgreSQL rather than relying on the browser.

-- The signature workflow already emits partially_signed after one of several
-- signers completes. The live constraint omitted that state, so valid multi-
-- signer flows could fail at the first partial completion.
ALTER TABLE public.signature_requests
  DROP CONSTRAINT IF EXISTS signature_requests_status_check;
ALTER TABLE public.signature_requests
  ADD CONSTRAINT signature_requests_status_check
  CHECK (status IN ('draft', 'pending', 'viewed', 'partially_signed', 'signed', 'declined', 'expired', 'voided'));

CREATE OR REPLACE FUNCTION public.mark_signature_viewed(p_token text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_signer_id uuid;
  v_request_id uuid;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN;
  END IF;

  -- Keep the same signer-then-request lock order as record_signature.
  SELECT s.id, s.request_id
    INTO v_signer_id, v_request_id
  FROM public.signature_signers AS s
  WHERE s.signing_token = p_token
    AND s.status IN ('pending', 'viewed')
  FOR UPDATE OF s;

  IF v_signer_id IS NULL THEN
    RETURN;
  END IF;

  SELECT r.id
    INTO v_request_id
  FROM public.signature_requests AS r
  WHERE r.id = v_request_id
    AND (r.expires_at IS NULL OR r.expires_at > now())
    AND r.status IN ('pending', 'viewed', 'partially_signed')
  FOR UPDATE OF r;

  IF v_request_id IS NULL THEN
    RETURN;
  END IF;

  UPDATE public.signature_signers
  SET viewed_at = COALESCE(viewed_at, now()),
      status = CASE WHEN status = 'pending' THEN 'viewed' ELSE status END
  WHERE id = v_signer_id
    AND status IN ('pending', 'viewed');
END;
$function$;

CREATE OR REPLACE FUNCTION public.decline_signature(p_token text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_signer_id uuid;
  v_request_id uuid;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN;
  END IF;

  -- Use the same signer-then-request lock order as record_signature.
  SELECT s.id, s.request_id
    INTO v_signer_id, v_request_id
  FROM public.signature_signers AS s
  WHERE s.signing_token = p_token
    AND s.status IN ('pending', 'viewed')
  FOR UPDATE OF s;

  IF v_signer_id IS NULL THEN
    RETURN;
  END IF;

  SELECT r.id
    INTO v_request_id
  FROM public.signature_requests AS r
  WHERE r.id = v_request_id
    AND (r.expires_at IS NULL OR r.expires_at > now())
    AND r.status IN ('pending', 'viewed', 'partially_signed')
  FOR UPDATE OF r;

  IF v_request_id IS NULL THEN
    RETURN;
  END IF;

  UPDATE public.signature_signers
  SET status = 'declined'
  WHERE id = v_signer_id
    AND status IN ('pending', 'viewed')
  RETURNING request_id INTO v_request_id;

  IF v_request_id IS NOT NULL THEN
    UPDATE public.signature_requests
    SET status = 'declined',
        updated_at = now()
    WHERE id = v_request_id
      AND (expires_at IS NULL OR expires_at > now())
      AND status IN ('pending', 'viewed', 'partially_signed');
  END IF;
END;
$function$;


CREATE OR REPLACE FUNCTION public.record_signature(
  p_token text,
  p_signature_image_url text,
  p_ip_address inet DEFAULT NULL,
  p_user_agent text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_signer record;
  v_request record;
  v_request_id uuid;
  v_remaining integer;
  v_url text;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN jsonb_build_object('error', 'invalid_or_already_signed');
  END IF;

  v_url := nullif(btrim(p_signature_image_url), '');
  IF v_url IS NULL OR length(v_url) > 2048 THEN
    RETURN jsonb_build_object('error', 'invalid_signature');
  END IF;

  SELECT * INTO v_signer
  FROM public.signature_signers
  WHERE signing_token = p_token
    AND status IN ('pending', 'viewed')
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'invalid_or_already_signed');
  END IF;

  v_request_id := v_signer.request_id;

  -- Only sent requests with outstanding signers are actionable. Drafts and
  -- terminal/expired requests cannot be signed even if a token leaks.
  SELECT * INTO v_request
  FROM public.signature_requests
  WHERE id = v_request_id
    AND (expires_at IS NULL OR expires_at > now())
    AND status IN ('pending', 'viewed', 'partially_signed')
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'invalid_or_expired_request');
  END IF;

  UPDATE public.signature_signers
  SET status = 'signed',
      signed_at = now(),
      signature_image_url = v_url,
      ip_address = p_ip_address,
      user_agent = left(p_user_agent, 1024)
  WHERE id = v_signer.id
    AND status IN ('pending', 'viewed');

  IF NOT FOUND THEN
    RETURN jsonb_build_object('error', 'invalid_or_already_signed');
  END IF;

  SELECT count(*) INTO v_remaining
  FROM public.signature_signers
  WHERE request_id = v_request_id
    AND status NOT IN ('signed', 'declined');

  IF v_remaining = 0 THEN
    UPDATE public.signature_requests
    SET status = 'signed',
        updated_at = now()
    WHERE id = v_request_id
      AND status IN ('pending', 'viewed', 'partially_signed');
  ELSE
    UPDATE public.signature_requests
    SET status = 'partially_signed',
        updated_at = now()
    WHERE id = v_request_id
      AND status IN ('pending', 'viewed');
  END IF;

  RETURN jsonb_build_object('ok', true, 'completed', v_remaining = 0);
END;
$function$;

-- The public signing page must be able to resolve its bearer token, but
-- draft, expired and voided requests must not disclose the document URL.
-- Signed/declined requests remain readable so the holder can see final status.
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

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', s.id,
        'name', s.name,
        'email', s.email,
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

-- Preserve the intended unauthenticated bearer-token flow. The guard is inside
-- each function and does not broaden any EXECUTE grants.
REVOKE ALL ON FUNCTION public.get_signature_request_by_token(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_signature_request_by_token(text) TO anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.mark_signature_viewed(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.mark_signature_viewed(text) TO anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.decline_signature(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.decline_signature(text) TO anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.record_signature(text, text, inet, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.record_signature(text, text, inet, text) TO anon, authenticated, service_role;
