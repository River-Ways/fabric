CREATE OR REPLACE FUNCTION public.get_invite_info(invite_id text)
RETURNS TABLE(p_business_id uuid, p_business_name text, p_role text, p_email text, p_invited_by_name text, p_valid boolean, p_expires_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $function$
BEGIN
  IF invite_id IS NULL OR length(btrim(invite_id)) < 32 THEN
    RETURN;
  END IF;
  RETURN QUERY
  SELECT i.business_id, b.name, i.role, i.email,
         COALESCE(s.name, 'Admin'),
         (NOT i.used AND (i.expires_at IS NULL OR i.expires_at > now())),
         i.expires_at
  FROM public.invites i
  JOIN public.businesses b ON b.id = i.business_id
  LEFT JOIN public.staff s ON s.id = i.created_by
  WHERE i.token = btrim(invite_id)
    AND i.used = false
    AND (i.expires_at IS NULL OR i.expires_at > now());
END;
$function$;

CREATE OR REPLACE FUNCTION public.accept_invite(p_token text, p_staff_name text DEFAULT NULL)
RETURNS TABLE(p_business_id uuid, p_staff_id uuid, p_role text)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_invite RECORD;
  v_staff_id uuid;
  v_user_email text;
  v_staff_name text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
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

REVOKE EXECUTE ON FUNCTION public.get_invite_info(text) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_invite_info(text) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.accept_invite(text,text) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_invite(text,text) TO authenticated;
