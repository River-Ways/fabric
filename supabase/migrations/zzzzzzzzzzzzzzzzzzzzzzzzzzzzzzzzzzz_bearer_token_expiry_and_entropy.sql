-- Harden all bearer-token lifecycles. All inspected token tables were empty
-- in production at preparation time; updates below also safely backfill any
-- null legacy expiries before NOT NULL constraints are applied.
-- Token-bearing records require high-entropy values and finite lifetimes.
ALTER TABLE public.quotes
  ALTER COLUMN access_token SET DEFAULT encode(gen_random_bytes(32), 'hex'),
  ALTER COLUMN expires_at SET DEFAULT (now() + interval '30 days');
UPDATE public.quotes
SET access_token=COALESCE(access_token,encode(gen_random_bytes(32),'hex')),
    expires_at=COALESCE(expires_at,valid_until,created_at+interval '30 days',now()+interval '30 days')
WHERE access_token IS NULL OR expires_at IS NULL;
ALTER TABLE public.quotes
  ALTER COLUMN access_token SET NOT NULL,
  ALTER COLUMN expires_at SET NOT NULL;

ALTER TABLE public.signature_requests
  ALTER COLUMN expires_at SET DEFAULT (now() + interval '30 days');
UPDATE public.signature_requests
SET expires_at=COALESCE(expires_at,created_at+interval '30 days',now()+interval '30 days')
WHERE expires_at IS NULL;
ALTER TABLE public.signature_requests
  ALTER COLUMN expires_at SET NOT NULL;

ALTER TABLE public.signature_signers
  ALTER COLUMN signing_token SET DEFAULT encode(gen_random_bytes(32), 'hex');
UPDATE public.signature_signers
SET signing_token=encode(gen_random_bytes(32),'hex')
WHERE signing_token IS NULL;
ALTER TABLE public.signature_signers
  ALTER COLUMN signing_token SET NOT NULL;

ALTER TABLE public.invites
  ALTER COLUMN token SET DEFAULT encode(gen_random_bytes(32), 'hex');
ALTER TABLE public.portal_invitations
  ALTER COLUMN token SET DEFAULT encode(gen_random_bytes(32), 'hex'),
  ALTER COLUMN expires_at SET DEFAULT (now() + interval '30 days');
UPDATE public.portal_invitations
SET expires_at=COALESCE(expires_at,created_at+interval '30 days',now()+interval '30 days')
WHERE expires_at IS NULL;
ALTER TABLE public.portal_invitations
  ALTER COLUMN token SET NOT NULL,
  ALTER COLUMN expires_at SET NOT NULL;

ALTER TABLE public.portal_sessions
  ALTER COLUMN token SET DEFAULT encode(gen_random_bytes(32), 'hex'),
  ALTER COLUMN expires_at SET DEFAULT (now() + interval '7 days');
UPDATE public.portal_sessions
SET expires_at=COALESCE(expires_at,created_at+interval '7 days',now()+interval '7 days')
WHERE expires_at IS NULL;
ALTER TABLE public.portal_sessions
  ALTER COLUMN token SET NOT NULL,
  ALTER COLUMN expires_at SET NOT NULL;

ALTER TABLE public.meeting_participants
  ADD COLUMN IF NOT EXISTS guest_token_expires_at timestamptz;
UPDATE public.meeting_participants
SET guest_token_expires_at=COALESCE(created_at,now())+interval '30 days'
WHERE guest_token IS NOT NULL AND guest_token_expires_at IS NULL;

DO $constraints$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='meeting_guest_token_requires_expiry') THEN
    ALTER TABLE public.meeting_participants
      ADD CONSTRAINT meeting_guest_token_requires_expiry
      CHECK (guest_token IS NULL OR guest_token_expires_at IS NOT NULL);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='quotes_access_token_256bit_hex') THEN
    ALTER TABLE public.quotes ADD CONSTRAINT quotes_access_token_256bit_hex CHECK (access_token ~ '^[0-9a-f]{64}$');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='signature_signers_token_256bit_hex') THEN
    ALTER TABLE public.signature_signers ADD CONSTRAINT signature_signers_token_256bit_hex CHECK (signing_token ~ '^[0-9a-f]{64}$');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='invites_token_256bit_hex') THEN
    ALTER TABLE public.invites ADD CONSTRAINT invites_token_256bit_hex CHECK (token ~ '^[0-9a-f]{64}$');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='portal_invitations_token_256bit_hex') THEN
    ALTER TABLE public.portal_invitations ADD CONSTRAINT portal_invitations_token_256bit_hex CHECK (token ~ '^[0-9a-f]{64}$');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='portal_sessions_token_256bit_hex') THEN
    ALTER TABLE public.portal_sessions ADD CONSTRAINT portal_sessions_token_256bit_hex CHECK (token ~ '^[0-9a-f]{64}$');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname='meeting_guest_token_256bit_hex') THEN
    ALTER TABLE public.meeting_participants ADD CONSTRAINT meeting_guest_token_256bit_hex
      CHECK (guest_token IS NULL OR guest_token ~ '^[0-9a-f]{64}$');
  END IF;
END
$constraints$;

CREATE INDEX IF NOT EXISTS idx_meeting_guest_token_expiry
  ON public.meeting_participants(meeting_id,guest_token,guest_token_expires_at)
  WHERE guest_token IS NOT NULL;


-- Public signing actions are mediated by the rate-limited signature-public Edge Function.
REVOKE EXECUTE ON FUNCTION public.get_signature_request_by_token(text)
  FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.mark_signature_viewed(text)
  FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.record_signature(text, text, inet, text)
  FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.decline_signature(text)
  FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.get_signature_request_by_token(text) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_signature_viewed(text) TO service_role;
GRANT EXECUTE ON FUNCTION public.record_signature(text, text, inet, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.decline_signature(text) TO service_role;


CREATE OR REPLACE FUNCTION public.create_quote(p_lead_id uuid, p_title text, p_items jsonb DEFAULT '[]'::jsonb, p_request_id uuid DEFAULT NULL::uuid, p_subtotal numeric DEFAULT NULL::numeric, p_vat numeric DEFAULT 0, p_valid_until timestamp with time zone DEFAULT NULL::timestamp with time zone, p_assigned_to uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_business UUID; v_contact UUID; v_id UUID; v_total NUMERIC; v_subtotal NUMERIC; v_lead public.leads%ROWTYPE; v_req_business UUID; v_assignee_business UUID;
BEGIN
  SELECT * INTO v_lead FROM public.leads WHERE id=p_lead_id;
  IF v_lead.id IS NULL THEN RAISE EXCEPTION 'lead not found'; END IF;
  v_business:=v_lead.business_id;
  IF NOT EXISTS(SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id=v_business) THEN RAISE EXCEPTION 'not a member'; END IF;
  IF p_request_id IS NOT NULL THEN
    SELECT business_id INTO v_req_business FROM public.lead_requests WHERE id=p_request_id AND lead_id=p_lead_id;
    IF v_req_business IS DISTINCT FROM v_business THEN RAISE EXCEPTION 'invalid request'; END IF;
  END IF;
  IF p_assigned_to IS NOT NULL THEN
    SELECT business_id INTO v_assignee_business FROM public.staff WHERE id=p_assigned_to AND COALESCE(is_active,active,true);
    IF v_assignee_business IS DISTINCT FROM v_business THEN RAISE EXCEPTION 'invalid assignee'; END IF;
  END IF;
  IF (p_subtotal IS NOT NULL AND p_subtotal < 0) OR COALESCE(p_vat,0) < 0 THEN RAISE EXCEPTION 'negative quote amount'; END IF;
  IF p_valid_until IS NOT NULL AND p_valid_until <= NOW() THEN RAISE EXCEPTION 'quote expiry must be in the future'; END IF;
  v_contact:=(SELECT c.id FROM public.contacts c WHERE c.lead_id=p_lead_id AND c.business_id=v_business LIMIT 1);
  v_subtotal:=COALESCE(p_subtotal,(SELECT SUM((item->>'quantity')::numeric*(item->>'unit_price')::numeric) FROM jsonb_array_elements(COALESCE(p_items,'[]'::jsonb)) AS item));
  IF COALESCE(v_subtotal,0) < 0 THEN RAISE EXCEPTION 'negative quote subtotal'; END IF;
  v_total:=COALESCE(v_subtotal,0)+COALESCE(p_vat,0);
  INSERT INTO public.quotes(business_id,quote_number,lead_id,request_id,contact_id,client_name,client_email,title,items,subtotal,vat_amount,total,valid_until,assigned_to,access_token,status)
  VALUES(v_business,'Q-'||upper(substring(encode(gen_random_bytes(6),'hex') from 1 for 10)),p_lead_id,p_request_id,v_contact,v_lead.full_name,v_lead.email,p_title,COALESCE(p_items,'[]'::jsonb),COALESCE(v_subtotal,0),COALESCE(p_vat,0),v_total,p_valid_until,COALESCE(p_assigned_to,(SELECT id FROM public.staff WHERE user_id=auth.uid() AND business_id=v_business LIMIT 1)),encode(gen_random_bytes(32),'hex'),'draft') RETURNING id INTO v_id;
  RETURN v_id;
END; $function$;

CREATE OR REPLACE FUNCTION public.get_quote_by_token(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  q public.quotes%ROWTYPE;
  v_status TEXT;
  v_business_name TEXT;
BEGIN
  IF p_token IS NULL OR p_token !~ '^[0-9a-f]{64}
    RETURN NULL;
  END IF;

  SELECT * INTO q
  FROM public.quotes
  WHERE access_token = p_token
    AND expires_at > NOW()
  LIMIT 1;

  IF NOT FOUND OR q.status = 'draft' THEN
    RETURN NULL;
  END IF;

  v_status := q.status;
  IF q.status IN ('sent', 'viewed') AND q.valid_until IS NOT NULL AND q.valid_until <= NOW() THEN
    v_status := 'expired';
  ELSIF q.status = 'sent' THEN
    UPDATE public.quotes
    SET status = 'viewed', updated_at = NOW()
    WHERE id = q.id AND status = 'sent';
    IF FOUND THEN v_status := 'viewed'; END IF;
  END IF;

  SELECT b.name INTO v_business_name
  FROM public.businesses b WHERE b.id = q.business_id;

  RETURN jsonb_build_object(
    'id', q.id,
    'title', q.title,
    'items', q.items,
    'subtotal', q.subtotal,
    'vat_amount', q.vat_amount,
    'total', q.total,
    'status', v_status,
    'valid_until', q.valid_until,
    'business_name', v_business_name
  );
END;
$function$
 THEN
    RETURN NULL;
  END IF;

  SELECT * INTO q
  FROM public.quotes
  WHERE access_token = p_token
    AND (expires_at IS NULL OR expires_at > NOW())
  LIMIT 1;

  IF NOT FOUND OR q.status = 'draft' THEN
    RETURN NULL;
  END IF;

  v_status := q.status;
  IF q.status IN ('sent', 'viewed') AND q.valid_until IS NOT NULL AND q.valid_until <= NOW() THEN
    v_status := 'expired';
  ELSIF q.status = 'sent' THEN
    UPDATE public.quotes
    SET status = 'viewed', updated_at = NOW()
    WHERE id = q.id AND status = 'sent';
    IF FOUND THEN v_status := 'viewed'; END IF;
  END IF;

  SELECT b.name INTO v_business_name
  FROM public.businesses b WHERE b.id = q.business_id;

  RETURN jsonb_build_object(
    'id', q.id,
    'title', q.title,
    'items', q.items,
    'subtotal', q.subtotal,
    'vat_amount', q.vat_amount,
    'total', q.total,
    'status', v_status,
    'valid_until', q.valid_until,
    'business_name', v_business_name
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.respond_to_quote(p_token text, p_accept boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  q public.quotes%ROWTYPE;
  v_status TEXT;
BEGIN
  IF p_token IS NULL OR p_token !~ '^[0-9a-f]{64}
    RETURN FALSE;
  END IF;

  SELECT * INTO q
  FROM public.quotes
  WHERE access_token = p_token
    AND expires_at > NOW()
  FOR UPDATE;

  IF NOT FOUND OR q.status = 'draft' THEN
    RETURN FALSE;
  END IF;

  IF q.status IN ('accepted', 'rejected', 'converted', 'expired') THEN
    RETURN FALSE;
  END IF;

  IF q.status NOT IN ('sent', 'viewed') THEN
    RETURN FALSE;
  END IF;

  IF q.valid_until IS NOT NULL AND q.valid_until <= NOW() THEN
    RETURN FALSE;
  END IF;

  UPDATE public.quotes
  SET status = CASE WHEN p_accept THEN 'accepted' ELSE 'rejected' END,
      updated_at = NOW()
  WHERE id = q.id AND status IN ('sent', 'viewed');

  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  IF p_accept AND q.request_id IS NOT NULL THEN
    UPDATE public.lead_requests
    SET status = 'accepted', updated_at = NOW()
    WHERE id = q.request_id AND business_id = q.business_id;
  END IF;

  RETURN TRUE;
END;
$function$
 THEN
    RETURN FALSE;
  END IF;

  SELECT * INTO q
  FROM public.quotes
  WHERE access_token = p_token
    AND (expires_at IS NULL OR expires_at > NOW())
  FOR UPDATE;

  IF NOT FOUND OR q.status = 'draft' THEN
    RETURN FALSE;
  END IF;

  IF q.status IN ('accepted', 'rejected', 'converted', 'expired') THEN
    RETURN FALSE;
  END IF;

  IF q.status NOT IN ('sent', 'viewed') THEN
    RETURN FALSE;
  END IF;

  IF q.valid_until IS NOT NULL AND q.valid_until <= NOW() THEN
    RETURN FALSE;
  END IF;

  UPDATE public.quotes
  SET status = CASE WHEN p_accept THEN 'accepted' ELSE 'rejected' END,
      updated_at = NOW()
  WHERE id = q.id AND status IN ('sent', 'viewed');

  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  IF p_accept AND q.request_id IS NOT NULL THEN
    UPDATE public.lead_requests
    SET status = 'accepted', updated_at = NOW()
    WHERE id = q.request_id AND business_id = q.business_id;
  END IF;

  RETURN TRUE;
END;
$function$;

CREATE OR REPLACE FUNCTION public.accept_portal_invitation(p_token text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_id uuid;
BEGIN
  IF p_token IS NULL OR p_token !~ '^[0-9a-f]{64}
  UPDATE public.portal_invitations
  SET status='accepted', accepted_at=now()
  WHERE token=p_token AND status='pending' AND expires_at>now()
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$function$
 THEN RETURN NULL; END IF;
  UPDATE public.portal_invitations
  SET status='accepted', accepted_at=now()
  WHERE token=p_token AND status='pending' AND expires_at>now()
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.accept_invite(p_token text, p_staff_name text DEFAULT NULL::text)
 RETURNS TABLE(p_business_id uuid, p_staff_id uuid, p_role text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_invite RECORD;
  v_staff_id uuid;
  v_user_email text;
  v_staff_name text;
BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled();
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;
  IF p_token IS NULL OR p_token !~ '^[0-9a-f]{64}
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT * INTO v_invite
  FROM public.invites i
  WHERE i.token = btrim(p_token)
    AND i.used = false
    AND i.expires_at > now();

  IF v_invite IS NULL THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT u.email INTO v_user_email FROM auth.users u WHERE u.id = auth.uid();
  IF lower(btrim(v_invite.email)) IS DISTINCT FROM lower(btrim(v_user_email)) THEN
    RAISE EXCEPTION 'Email mismatch - use the invited email address';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid() AND s.business_id = v_invite.business_id
  ) THEN
    RAISE EXCEPTION 'Already a member of this business';
  END IF;

  v_staff_name := COALESCE(
    NULLIF(trim(p_staff_name), ''),
    (SELECT raw_user_meta_data->>'full_name' FROM auth.users WHERE id = auth.uid()),
    'Team member'
  );

  INSERT INTO public.staff (
    business_id, user_id, name, full_name, email, role, member_kind, onboarding_completed
  ) VALUES (
    v_invite.business_id, auth.uid(), v_staff_name, v_staff_name, v_invite.email,
    CASE WHEN v_invite.role IN ('owner','admin','manager','team_lead','staff') THEN v_invite.role ELSE 'staff' END,
    CASE WHEN v_invite.member_kind IN ('staff','consultant','vendor','expert','partner') THEN v_invite.member_kind ELSE 'staff' END,
    false
  ) RETURNING id INTO v_staff_id;

  UPDATE public.invites SET used = true, used_at = now() WHERE id = v_invite.id AND used = false;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invite was already accepted';
  END IF;

  RETURN QUERY SELECT v_invite.business_id, v_staff_id, v_invite.role;
END;
$function$
 THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT * INTO v_invite
  FROM public.invites i
  WHERE i.token = btrim(p_token)
    AND i.used = false
    AND (i.expires_at IS NULL OR i.expires_at > now());

  IF v_invite IS NULL THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT u.email INTO v_user_email FROM auth.users u WHERE u.id = auth.uid();
  IF lower(btrim(v_invite.email)) IS DISTINCT FROM lower(btrim(v_user_email)) THEN
    RAISE EXCEPTION 'Email mismatch - use the invited email address';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid() AND s.business_id = v_invite.business_id
  ) THEN
    RAISE EXCEPTION 'Already a member of this business';
  END IF;

  v_staff_name := COALESCE(
    NULLIF(trim(p_staff_name), ''),
    (SELECT raw_user_meta_data->>'full_name' FROM auth.users WHERE id = auth.uid()),
    'Team member'
  );

  INSERT INTO public.staff (
    business_id, user_id, name, full_name, email, role, member_kind, onboarding_completed
  ) VALUES (
    v_invite.business_id, auth.uid(), v_staff_name, v_staff_name, v_invite.email,
    CASE WHEN v_invite.role IN ('owner','admin','manager','team_lead','staff') THEN v_invite.role ELSE 'staff' END,
    CASE WHEN v_invite.member_kind IN ('staff','consultant','vendor','expert','partner') THEN v_invite.member_kind ELSE 'staff' END,
    false
  ) RETURNING id INTO v_staff_id;

  UPDATE public.invites SET used = true, used_at = now() WHERE id = v_invite.id AND used = false;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invite was already accepted';
  END IF;

  RETURN QUERY SELECT v_invite.business_id, v_staff_id, v_invite.role;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_invite_info(invite_id text)
 RETURNS TABLE(p_business_id uuid, p_business_name text, p_role text, p_email text, p_invited_by_name text, p_valid boolean, p_expires_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF invite_id IS NULL OR invite_id !~ '^[0-9a-f]{64}
    RETURN;
  END IF;
  RETURN QUERY
  SELECT i.business_id, b.name, i.role, i.email,
         COALESCE(s.name, 'Admin'),
         (NOT i.used AND i.expires_at > now()),
         i.expires_at
  FROM public.invites i
  JOIN public.businesses b ON b.id = i.business_id
  LEFT JOIN public.staff s ON s.id = i.created_by
  WHERE i.token = btrim(invite_id)
    AND i.used = false
    AND i.expires_at > now();
END;
$function$
 THEN
    RETURN;
  END IF;
  RETURN QUERY
  SELECT i.business_id, b.name, i.role, i.email,
         COALESCE(s.name, 'Admin'),
         (NOT i.used AND i.expires_at > now()),
         i.expires_at
  FROM public.invites i
  JOIN public.businesses b ON b.id = i.business_id
  LEFT JOIN public.staff s ON s.id = i.created_by
  WHERE i.token = btrim(invite_id)
    AND i.used = false
    AND i.expires_at > now();
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_portal_session(p_invitation_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_token text;
BEGIN
  IF p_invitation_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.portal_invitations
    WHERE id=p_invitation_id AND status='accepted' AND expires_at>now()
  ) THEN
    RAISE EXCEPTION 'Portal invitation is not accepted or has expired'
      USING ERRCODE='42501';
  END IF;
  v_token:=encode(gen_random_bytes(32),'hex');
  INSERT INTO public.portal_sessions(invitation_id,token,expires_at)
  VALUES(p_invitation_id,v_token,now()+interval '7 days');
  RETURN v_token;
END;
$function$;

CREATE OR REPLACE FUNCTION public.verify_portal_session(p_token text)
 RETURNS TABLE(invitation_id uuid, business_id uuid, email text, can_view_invoices boolean, can_view_quotes boolean, can_view_projects boolean, can_submit_tickets boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF p_token IS NULL OR p_token !~ '^[0-9a-f]{64} RETURN; END IF;
  UPDATE public.portal_sessions SET last_active_at=now()
  WHERE token=p_token AND expires_at>now();
  RETURN QUERY
  SELECT pi.id,pi.business_id,pi.email,pi.can_view_invoices,pi.can_view_quotes,pi.can_view_projects,pi.can_submit_tickets
  FROM public.portal_sessions ps
  JOIN public.portal_invitations pi ON pi.id=ps.invitation_id
  WHERE ps.token=p_token AND ps.expires_at>now() AND pi.status='accepted' AND pi.expires_at>now()
  LIMIT 1;
END;
$function$
 THEN RETURN; END IF;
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
  IF p_token IS NULL OR p_token !~ '^[0-9a-f]{64}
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
    AND expires_at > now()
    AND status IN ('pending', 'sent', 'viewed', 'partially_signed', 'signed', 'declined')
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
$function$
 THEN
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
  IF p_token IS NULL OR p_token !~ '^[0-9a-f]{64}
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
    AND r.expires_at > now()
    AND r.status IN ('pending', 'sent', 'viewed', 'partially_signed')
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
      AND expires_at > now()
      AND status IN ('pending', 'sent', 'viewed', 'partially_signed');
  END IF;
END;
$function$
 THEN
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
    AND r.status IN ('pending', 'sent', 'viewed', 'partially_signed')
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
      AND status IN ('pending', 'sent', 'viewed', 'partially_signed');
  END IF;
END;
$function$;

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
  IF p_token IS NULL OR p_token !~ '^[0-9a-f]{64}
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
    AND r.expires_at > now()
    AND r.status IN ('pending', 'sent', 'viewed', 'partially_signed')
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
$function$
 THEN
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

CREATE OR REPLACE FUNCTION public.record_signature(p_token text, p_signature_image_url text, p_ip_address inet DEFAULT NULL::inet, p_user_agent text DEFAULT NULL::text)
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
  IF p_token IS NULL OR p_token !~ '^[0-9a-f]{64}
    RETURN jsonb_build_object('error', 'invalid_or_already_signed');
  END IF;

  v_url := nullif(btrim(p_signature_image_url), '');
  IF v_url IS NULL OR length(v_url) > 350000 OR v_url !~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/]+={0,2}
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
    AND expires_at > now()
    AND status IN ('pending', 'sent', 'viewed', 'partially_signed')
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
      AND status IN ('pending', 'sent', 'viewed', 'partially_signed');
  ELSE
    UPDATE public.signature_requests
    SET status = 'partially_signed',
        updated_at = now()
    WHERE id = v_request_id
      AND status IN ('pending', 'sent', 'viewed');
  END IF;

  RETURN jsonb_build_object('ok', true, 'completed', v_remaining = 0);
END;
$function$
 THEN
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
$function$
 THEN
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
$function$
 THEN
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

CREATE OR REPLACE FUNCTION public.generate_meeting_token(p_meeting_id uuid, p_guest_email text, p_guest_name text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_business_id uuid; v_staff record; v_token text; v_name text; v_meeting_end timestamptz; v_expires_at timestamptz;
BEGIN
  SELECT business_id, scheduled_end INTO v_business_id, v_meeting_end FROM public.meetings WHERE id=p_meeting_id;
  IF v_business_id IS NULL THEN RAISE EXCEPTION 'Meeting not found'; END IF;
  SELECT * INTO v_staff FROM public.get_current_staff() s WHERE s.business_id=v_business_id LIMIT 1;
  IF v_staff.id IS NULL OR v_staff.role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Not authorized to invite guests'; END IF;
  IF NULLIF(trim(p_guest_email),'') IS NULL THEN RAISE EXCEPTION 'Guest email is required'; END IF;
  v_name:=COALESCE(NULLIF(trim(p_guest_name),''),trim(p_guest_email));
  v_token:=encode(gen_random_bytes(32),'hex');
  v_expires_at:=GREATEST(COALESCE(v_meeting_end,now()+interval '7 days'),now()+interval '7 days')+interval '1 day';
  INSERT INTO public.meeting_participants(meeting_id,guest_name,guest_email,guest_token,guest_token_expires_at,role,status) VALUES(p_meeting_id,v_name,trim(p_guest_email),v_token,v_expires_at,'guest','invited');
  INSERT INTO public.meeting_participant_events(meeting_id,participant_id,event_type) SELECT p_meeting_id,id,'invited' FROM public.meeting_participants WHERE meeting_id=p_meeting_id AND guest_token=v_token;
  RETURN v_token;
END; $function$;

CREATE OR REPLACE FUNCTION public.join_meeting(p_meeting_id uuid, p_guest_token text DEFAULT NULL::text)
 RETURNS TABLE(participant_id uuid, authorized boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_business_id UUID;
  v_staff_id UUID;
  v_participant_id UUID;
  v_previous_status TEXT;
  v_previous_joined_at TIMESTAMPTZ;
  v_total_seconds INT := 0;
  v_is_guest BOOLEAN := p_guest_token IS NOT NULL;
BEGIN
  SELECT m.business_id INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found';
  END IF;

  IF v_is_guest THEN
    SELECT id, status, joined_at, COALESCE(total_seconds,0)
    INTO v_participant_id, v_previous_status, v_previous_joined_at, v_total_seconds
    FROM public.meeting_participants
    WHERE meeting_id = p_meeting_id
      AND guest_token = p_guest_token
      AND guest_token_expires_at > NOW()
      AND status IN ('invited','joined','left','disconnected')
    LIMIT 1;

    IF v_participant_id IS NULL THEN
      RETURN QUERY SELECT NULL::UUID, false;
      RETURN;
    END IF;
  ELSE
    SELECT s.id INTO v_staff_id
    FROM public.get_current_staff() s
    WHERE s.business_id = v_business_id
    LIMIT 1;

    IF v_staff_id IS NULL THEN
      RAISE EXCEPTION 'Not authorized to join this meeting';
    END IF;

    SELECT id, status, joined_at, COALESCE(total_seconds,0)
    INTO v_participant_id, v_previous_status, v_previous_joined_at, v_total_seconds
    FROM public.meeting_participants
    WHERE meeting_id = p_meeting_id AND staff_id = v_staff_id
    LIMIT 1;

    IF v_participant_id IS NULL THEN
      INSERT INTO public.meeting_participants (
        meeting_id, staff_id, user_id, role, status, joined_at
      )
      VALUES (
        p_meeting_id, v_staff_id, auth.uid(), 'participant', 'joined', NOW()
      )
      RETURNING id INTO v_participant_id;
    ELSE
      IF v_previous_status = 'joined' AND v_previous_joined_at IS NOT NULL THEN
        v_total_seconds := v_total_seconds +
          GREATEST(0, EXTRACT(EPOCH FROM (NOW() - v_previous_joined_at))::INT);
      END IF;

      UPDATE public.meeting_participants
      SET status = 'joined',
          joined_at = NOW(),
          left_at = NULL,
          total_seconds = v_total_seconds,
          updated_at = NOW()
      WHERE id = v_participant_id;
    END IF;
  END IF;

  IF v_is_guest THEN
    IF v_previous_status = 'joined' AND v_previous_joined_at IS NOT NULL THEN
      v_total_seconds := v_total_seconds +
        GREATEST(0, EXTRACT(EPOCH FROM (NOW() - v_previous_joined_at))::INT);
    END IF;

    UPDATE public.meeting_participants
    SET status = 'joined',
        joined_at = NOW(),
        left_at = NULL,
        total_seconds = v_total_seconds,
        updated_at = NOW()
    WHERE id = v_participant_id;
  END IF;

  INSERT INTO public.meeting_participant_events (
    meeting_id, participant_id, event_type, metadata
  )
  VALUES (
    p_meeting_id,
    v_participant_id,
    CASE WHEN v_previous_status IS NULL OR v_previous_status = 'invited'
         THEN 'joined'
         ELSE 'rejoined'
    END,
    jsonb_build_object('source','native_avenize_meeting')
  );

  UPDATE public.meetings
  SET status = 'live',
      actual_start = COALESCE(actual_start, NOW()),
      updated_at = NOW()
  WHERE id = p_meeting_id
    AND status IN ('scheduled','starting','in_progress');

  PERFORM public.emit_business_event(
    p_business_id := v_business_id,
    p_event_type := CASE
      WHEN v_previous_status IS NULL OR v_previous_status = 'invited'
      THEN 'meeting_joined'
      ELSE 'meeting_rejoined'
    END,
    p_entity_type := 'meeting',
    p_entity_id := p_meeting_id,
    p_payload := jsonb_build_object(
      'meeting_id', p_meeting_id,
      'participant_id', v_participant_id,
      'is_guest', v_is_guest,
      'previous_status', v_previous_status
    ),
    p_actor_id := v_staff_id
  );

  RETURN QUERY SELECT v_participant_id, true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_meeting_join_attempt(p_meeting_id uuid, p_guest_token text DEFAULT NULL::text)
 RETURNS TABLE(participant_id uuid, authorized boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_business_id UUID;
  v_staff_id UUID;
  v_participant_id UUID;
  v_is_guest BOOLEAN := p_guest_token IS NOT NULL;
BEGIN
  SELECT m.business_id INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  IF v_business_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, false;
    RETURN;
  END IF;

  IF v_is_guest THEN
    SELECT id INTO v_participant_id
    FROM public.meeting_participants
    WHERE meeting_id = p_meeting_id
      AND guest_token = p_guest_token
      AND guest_token_expires_at > NOW()
      AND status IN ('invited','joined','left','disconnected')
    LIMIT 1;

    IF v_participant_id IS NULL THEN
      RETURN QUERY SELECT NULL::UUID, false;
      RETURN;
    END IF;
  ELSE
    SELECT s.id INTO v_staff_id
    FROM public.get_current_staff() s
    WHERE s.business_id = v_business_id
    LIMIT 1;

    IF v_staff_id IS NULL THEN
      RETURN QUERY SELECT NULL::UUID, false;
      RETURN;
    END IF;

    INSERT INTO public.meeting_participants (
      meeting_id, staff_id, user_id, role, status, invited_at
    )
    VALUES (
      p_meeting_id, v_staff_id, auth.uid(), 'participant', 'invited', NOW()
    )
    ON CONFLICT (meeting_id, staff_id) WHERE staff_id IS NOT NULL
    DO UPDATE SET updated_at = NOW()
    RETURNING id INTO v_participant_id;
  END IF;

  INSERT INTO public.meeting_participant_events (
    meeting_id, participant_id, event_type, metadata
  )
  VALUES (
    p_meeting_id,
    v_participant_id,
    'join_attempt',
    jsonb_build_object('source','native_avenize_meeting')
  );

  RETURN QUERY SELECT v_participant_id, true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.send_meeting_chat_guest(p_meeting_id uuid, p_guest_token text, p_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$ DECLARE v_business_id UUID;v_guest_name TEXT;v_id UUID;BEGIN IF p_body IS NULL OR length(trim(p_body))=0 THEN RAISE EXCEPTION 'Message body is required';END IF;SELECT m.business_id INTO v_business_id FROM public.meetings m WHERE m.id=p_meeting_id;IF v_business_id IS NULL THEN RAISE EXCEPTION 'Meeting not found';END IF;SELECT p.guest_name INTO v_guest_name FROM public.meeting_participants p WHERE p.meeting_id=p_meeting_id AND p.guest_token=p_guest_token AND p.guest_token_expires_at>NOW() AND p.status IN('invited','joined','left') LIMIT 1;IF v_guest_name IS NULL THEN RAISE EXCEPTION 'Invalid guest token';END IF;PERFORM set_config('meeting.guest_token',p_guest_token,true);INSERT INTO public.meeting_chat_messages(meeting_id,business_id,guest_token,guest_name,body) VALUES(p_meeting_id,v_business_id,p_guest_token,v_guest_name,trim(p_body)) RETURNING id INTO v_id;RETURN v_id;END;$function$;
