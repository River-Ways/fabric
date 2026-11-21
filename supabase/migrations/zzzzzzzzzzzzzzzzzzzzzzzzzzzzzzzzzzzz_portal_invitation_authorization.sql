-- Harden client-portal invitation creation and remove the broken app_config dependency.
-- The active portal acceptance route is not yet implemented; email delivery is
-- separately feature-gated until that route is available.
CREATE OR REPLACE FUNCTION public.generate_portal_invitation(p_email text, p_name text DEFAULT NULL::text, p_can_view_invoices boolean DEFAULT true, p_can_view_quotes boolean DEFAULT true, p_can_view_projects boolean DEFAULT false, p_can_submit_tickets boolean DEFAULT true)
 RETURNS TABLE(invitation_id uuid, token text, url text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_staff public.staff%ROWTYPE; v_invitation_id uuid; v_token text; v_url text; v_rate_allowed boolean;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_staff FROM public.staff WHERE user_id=auth.uid() AND coalesce(is_active,active,true) LIMIT 1;
 IF v_staff.id IS NULL OR v_staff.role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF;
 v_rate_allowed := public.check_edge_rate_limit(
   'portal-invite-create-user:' || auth.uid()::text,
   'portal_invitation_create', 5, 3600
 );
 IF v_rate_allowed IS DISTINCT FROM TRUE THEN
   RAISE EXCEPTION 'Too many portal invitations. Try again later.' USING ERRCODE='P0001';
 END IF;
 IF p_email IS NULL OR btrim(p_email)='' OR length(btrim(p_email))>254 OR position('@' in p_email)<2 THEN
   RAISE EXCEPTION 'Email is invalid' USING ERRCODE='22023';
 END IF;
 IF p_name IS NOT NULL AND length(p_name)>120 THEN
   RAISE EXCEPTION 'Name is too long' USING ERRCODE='22023';
 END IF;
 IF EXISTS (
   SELECT 1 FROM public.portal_invitations
   WHERE business_id=v_staff.business_id
     AND lower(email)=lower(btrim(p_email))
     AND status='pending'
     AND expires_at>now()
 ) THEN
   RAISE EXCEPTION 'A pending portal invitation already exists for this email' USING ERRCODE='23505';
 END IF;
 v_token:=encode(gen_random_bytes(32),'hex');
 INSERT INTO public.portal_invitations(id,business_id,email,name,token,can_view_invoices,can_view_quotes,can_view_projects,can_submit_tickets,created_by)
 VALUES(gen_random_uuid(),v_staff.business_id,lower(btrim(p_email)),p_name,v_token,p_can_view_invoices,p_can_view_quotes,p_can_view_projects,p_can_submit_tickets,v_staff.id)
 RETURNING id INTO v_invitation_id;
 v_url:='/portal/invite/' || v_token;
 RETURN QUERY SELECT v_invitation_id,v_token,v_url;
END; $function$;
CREATE OR REPLACE FUNCTION public.get_portal_invitation(p_token text)
 RETURNS portal_invitations
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE result public.portal_invitations;
BEGIN
  IF p_token IS NULL OR p_token !~ '^[0-9a-f]{64}$' THEN RETURN NULL; END IF;
  SELECT * INTO result FROM public.portal_invitations
  WHERE token=p_token AND status='pending' AND expires_at>now()
  LIMIT 1;
  RETURN result;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.get_portal_invitation(text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_portal_invitation(text)
  TO service_role;

DO $legacy$
BEGIN
  IF to_regprocedure('public.queue_portal_invitation_email(uuid,text)') IS NOT NULL THEN
    EXECUTE 'REVOKE EXECUTE ON FUNCTION public.queue_portal_invitation_email(uuid,text) FROM PUBLIC, anon, authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.queue_portal_invitation_email(uuid,text) TO service_role';
  END IF;
END
$legacy$;
