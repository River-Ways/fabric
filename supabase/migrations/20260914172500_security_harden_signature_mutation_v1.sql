CREATE OR REPLACE FUNCTION public.record_signature(p_token text, p_signature_image_url text, p_ip_address inet DEFAULT NULL::inet, p_user_agent text DEFAULT NULL::text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_signer RECORD;
  v_request RECORD;
  v_request_id UUID;
  v_remaining INTEGER;
  v_url TEXT;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN jsonb_build_object('error','invalid_or_already_signed');
  END IF;
  v_url := nullif(btrim(p_signature_image_url), '');
  IF v_url IS NULL OR length(v_url) > 2048 THEN
    RETURN jsonb_build_object('error','invalid_signature');
  END IF;
  SELECT * INTO v_signer FROM public.signature_signers
  WHERE signing_token = p_token AND status IN ('pending','viewed') FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('error','invalid_or_already_signed'); END IF;
  v_request_id := v_signer.request_id;
  SELECT * INTO v_request FROM public.signature_requests
  WHERE id = v_request_id AND (expires_at IS NULL OR expires_at > now())
    AND status NOT IN ('signed','declined','voided') FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('error','invalid_or_expired_request'); END IF;
  UPDATE public.signature_signers SET status='signed', signed_at=NOW(),
    signature_image_url=v_url, ip_address=p_ip_address, user_agent=left(p_user_agent,1024)
  WHERE id=v_signer.id;
  SELECT COUNT(*) INTO v_remaining FROM public.signature_signers
  WHERE request_id=v_request_id AND status NOT IN ('signed','declined');
  IF v_remaining=0 THEN
    UPDATE public.signature_requests SET status='signed' WHERE id=v_request_id;
  ELSE
    UPDATE public.signature_requests SET status='partially_signed'
    WHERE id=v_request_id AND status NOT IN ('signed','voided');
  END IF;
  RETURN jsonb_build_object('ok',true,'completed',v_remaining=0);
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.record_signature(text,text,inet,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_signature(text,text,inet,text) TO authenticated, service_role;
