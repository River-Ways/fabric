-- Public bearer-token RPCs remain intentionally callable by anon,
-- but reject malformed/short bearer tokens before any privileged lookup.

CREATE OR REPLACE FUNCTION public.accept_portal_invitation(p_token text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_id uuid;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN RETURN NULL; END IF;
  UPDATE public.portal_invitations
  SET status='accepted', accepted_at=now()
  WHERE token=p_token AND status='pending' AND expires_at>now()
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.decline_signature(p_token text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_request_id uuid;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN RETURN; END IF;
  UPDATE public.signature_signers SET status='declined'
  WHERE signing_token=p_token AND status IN ('pending','viewed')
  RETURNING request_id INTO v_request_id;
  IF v_request_id IS NOT NULL THEN
    UPDATE public.signature_requests SET status='declined' WHERE id=v_request_id;
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_portal_invitation(p_token text)
RETURNS portal_invitations
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE result public.portal_invitations;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN RETURN NULL; END IF;
  SELECT * INTO result FROM public.portal_invitations
  WHERE token=p_token AND status='pending' AND expires_at>now()
  LIMIT 1;
  RETURN result;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_quote_by_token(p_token text)
RETURNS SETOF quotes
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN RETURN; END IF;
  RETURN QUERY SELECT q.* FROM public.quotes q
  WHERE q.access_token=p_token AND (q.expires_at IS NULL OR q.expires_at>NOW());
END;
$function$;

CREATE OR REPLACE FUNCTION public.mark_signature_viewed(p_token text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN RETURN; END IF;
  UPDATE public.signature_signers
  SET viewed_at=NOW(), status=CASE WHEN status='pending' THEN 'viewed' ELSE status END
  WHERE signing_token=p_token;
END;
$function$;

CREATE OR REPLACE FUNCTION public.respond_to_quote(p_token text, p_action text)
RETURNS quotes
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_quote public.quotes%ROWTYPE;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN RAISE EXCEPTION 'quote not found or expired'; END IF;
  IF p_action NOT IN ('accepted','rejected') THEN RAISE EXCEPTION 'invalid action'; END IF;
  SELECT * INTO v_quote FROM public.quotes WHERE access_token=p_token AND (expires_at IS NULL OR expires_at>NOW()) FOR UPDATE;
  IF v_quote.id IS NULL THEN RAISE EXCEPTION 'quote not found or expired'; END IF;
  IF v_quote.status IN ('accepted','rejected') THEN
    IF v_quote.status=p_action THEN RETURN v_quote; ELSE RAISE EXCEPTION 'quote is already finalized'; END IF;
  END IF;
  UPDATE public.quotes SET status=p_action,updated_at=NOW() WHERE id=v_quote.id RETURNING * INTO v_quote;
  IF v_quote.request_id IS NOT NULL AND p_action='accepted' THEN
    UPDATE public.lead_requests SET status='accepted',updated_at=NOW()
    WHERE id=v_quote.request_id AND business_id=v_quote.business_id;
  END IF;
  RETURN v_quote;
END;
$function$;

CREATE OR REPLACE FUNCTION public.verify_portal_session(p_token text)
RETURNS TABLE(invitation_id uuid, business_id uuid, email text, can_view_invoices boolean, can_view_quotes boolean, can_view_projects boolean, can_submit_tickets boolean)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN RETURN; END IF;
  UPDATE public.portal_sessions SET last_active_at=now()
  WHERE token=p_token AND expires_at>now();
  RETURN QUERY
  SELECT pi.id,pi.business_id,pi.email,pi.can_view_invoices,pi.can_view_quotes,pi.can_view_projects,pi.can_submit_tickets
  FROM public.portal_sessions ps
  JOIN public.portal_invitations pi ON pi.id=ps.invitation_id
  WHERE ps.token=p_token AND ps.expires_at>now() AND pi.status='accepted'
  LIMIT 1;
END;
$function$;
