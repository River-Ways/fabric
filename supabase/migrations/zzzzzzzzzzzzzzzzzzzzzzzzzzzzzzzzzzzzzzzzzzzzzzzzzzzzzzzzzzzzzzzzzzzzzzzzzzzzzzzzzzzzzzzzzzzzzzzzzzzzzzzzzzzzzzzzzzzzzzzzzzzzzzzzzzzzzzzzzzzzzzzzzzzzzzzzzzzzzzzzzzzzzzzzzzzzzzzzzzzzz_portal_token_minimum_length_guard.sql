-- Final-order hardening for public portal bearer-token entry points.
-- Tokens are generated as 64-character hex strings; reject short/null inputs
-- before any lookup or write to reduce cheap probing and accidental misuse.
BEGIN;

CREATE OR REPLACE FUNCTION public.accept_portal_invitation(p_token text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_invitation_id uuid;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN NULL;
  END IF;

  UPDATE public.portal_invitations
     SET status = 'accepted',
         accepted_at = now()
   WHERE token = p_token
     AND status = 'pending'
  RETURNING id INTO v_invitation_id;

  RETURN v_invitation_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.verify_portal_session(p_token text)
RETURNS TABLE (
  invitation_id uuid,
  business_id uuid,
  email text,
  can_view_invoices boolean,
  can_view_quotes boolean,
  can_view_projects boolean,
  can_submit_tickets boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN;
  END IF;

  UPDATE public.portal_sessions
     SET last_active_at = now()
   WHERE token = p_token
     AND expires_at > now();

  RETURN QUERY
  SELECT
    pi.id,
    pi.business_id,
    pi.email,
    pi.can_view_invoices,
    pi.can_view_quotes,
    pi.can_view_projects,
    pi.can_submit_tickets
  FROM public.portal_sessions AS ps
  JOIN public.portal_invitations AS pi
    ON pi.id = ps.invitation_id
  WHERE ps.token = p_token
    AND ps.expires_at > now()
    AND pi.status = 'accepted'
  LIMIT 1;
END;
$function$;

REVOKE ALL ON FUNCTION public.accept_portal_invitation(text) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.verify_portal_session(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_portal_invitation(text) TO anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.verify_portal_session(text) TO anon, authenticated, service_role;

COMMENT ON FUNCTION public.accept_portal_invitation(text) IS
  'Public portal invitation acceptance. Rejects null/short bearer tokens before lookup; fixed empty search_path.';
COMMENT ON FUNCTION public.verify_portal_session(text) IS
  'Public portal session verification. Rejects null/short bearer tokens before lookup; fixed empty search_path.';

COMMIT;
