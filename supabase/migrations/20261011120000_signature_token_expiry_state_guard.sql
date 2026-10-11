-- Close the public signing-token expiry/state gap identified in the live
-- SECURITY DEFINER review. Token possession does not override request expiry or
-- terminal request state. Keep the public token contract, but enforce these
-- invariants inside PostgreSQL rather than relying on the browser.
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
    AND r.status NOT IN ('signed', 'declined', 'voided', 'expired')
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
    AND r.status NOT IN ('signed', 'declined', 'voided', 'expired')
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
      AND status NOT IN ('signed', 'declined', 'voided', 'expired');
  END IF;
END;
$function$;

-- Preserve the intended unauthenticated bearer-token flow. The guard is inside
-- each function and does not broaden any EXECUTE grants.
REVOKE ALL ON FUNCTION public.mark_signature_viewed(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.mark_signature_viewed(text) TO anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.decline_signature(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.decline_signature(text) TO anon, authenticated, service_role;
