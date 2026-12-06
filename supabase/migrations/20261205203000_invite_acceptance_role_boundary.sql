-- Invitation creation already rejects owner-role grants. Enforce the same
-- boundary at acceptance so legacy or manually inserted invite rows cannot
-- elevate a new member to business owner.
BEGIN;

CREATE OR REPLACE FUNCTION public.accept_invite(
  p_token TEXT,
  p_staff_name TEXT DEFAULT NULL
)
RETURNS TABLE(p_business_id UUID, p_staff_id UUID, p_role TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_invite RECORD;
  v_staff_id UUID;
  v_user_email TEXT;
  v_staff_name TEXT;
  v_role TEXT;
  v_member_kind TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT *
  INTO v_invite
  FROM public.invites AS i
  WHERE i.token = btrim(p_token)
    AND i.used = false
    AND (i.expires_at IS NULL OR i.expires_at > now())
  FOR UPDATE;

  IF v_invite IS NULL THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  v_role := lower(btrim(COALESCE(v_invite.role, '')));
  IF v_role NOT IN ('admin', 'manager', 'team_lead', 'staff') THEN
    RAISE EXCEPTION 'This invitation role cannot be granted. Ask the workspace owner to issue a valid team invitation.'
      USING ERRCODE = '42501';
  END IF;

  v_member_kind := lower(btrim(COALESCE(v_invite.member_kind, 'staff')));
  IF v_member_kind NOT IN ('staff', 'consultant', 'vendor', 'expert', 'partner') THEN
    RAISE EXCEPTION 'Invalid invitation member kind' USING ERRCODE = '23514';
  END IF;

  SELECT u.email
  INTO v_user_email
  FROM auth.users AS u
  WHERE u.id = auth.uid();

  IF lower(btrim(v_invite.email)) IS DISTINCT FROM lower(btrim(v_user_email)) THEN
    RAISE EXCEPTION 'Email mismatch - use the invited email address' USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.staff AS s
    WHERE s.user_id = auth.uid()
      AND s.business_id = v_invite.business_id
  ) THEN
    RAISE EXCEPTION 'Already a member of this business';
  END IF;

  v_staff_name := COALESCE(
    NULLIF(trim(p_staff_name), ''),
    (SELECT raw_user_meta_data ->> 'full_name' FROM auth.users WHERE id = auth.uid()),
    'Team member'
  );

  INSERT INTO public.staff (
    business_id, user_id, name, full_name, email, role, member_kind, onboarding_completed
  )
  VALUES (
    v_invite.business_id, auth.uid(), v_staff_name, v_staff_name,
    v_invite.email, v_role, v_member_kind, false
  )
  RETURNING id INTO v_staff_id;

  UPDATE public.invites
  SET used = true, used_at = now()
  WHERE id = v_invite.id
    AND used = false;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invite was already accepted';
  END IF;

  RETURN QUERY SELECT v_invite.business_id, v_staff_id, v_role;
END;
$function$;

REVOKE ALL ON FUNCTION public.accept_invite(TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_invite(TEXT, TEXT) TO authenticated;

COMMENT ON FUNCTION public.accept_invite(TEXT, TEXT) IS
  'Accept an authenticated, email-matched invitation for a permitted non-owner member role. Business ownership is never granted through invitation acceptance.';

COMMIT;
