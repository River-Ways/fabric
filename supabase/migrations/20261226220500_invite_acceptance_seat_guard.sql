-- Restore the server-side seat check at the point an invite is redeemed.
--
-- create_invite checks capacity when the invitation is issued, but seats can
-- be consumed before the recipient accepts it. The current accept_invite
-- definition was later replaced without the seat check, so a valid token could
-- exceed the business plan limit.
--
-- Lock the invite to prevent double redemption and the business row to
-- serialize simultaneous acceptances against the same seat count.

BEGIN;

CREATE OR REPLACE FUNCTION public.accept_invite(
  p_token TEXT,
  p_staff_name TEXT DEFAULT NULL
) RETURNS TABLE(p_business_id UUID, p_staff_id UUID, p_role TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_invite RECORD;
  v_staff_id UUID;
  v_user_email TEXT;
  v_staff_name TEXT;
  v_seat_ok BOOLEAN;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT *
    INTO v_invite
    FROM public.invites i
   WHERE i.token = btrim(p_token)
     AND i.used = FALSE
     AND (i.expires_at IS NULL OR i.expires_at > now())
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT u.email
    INTO v_user_email
    FROM auth.users u
   WHERE u.id = auth.uid();

  IF lower(btrim(v_invite.email)) IS DISTINCT FROM lower(btrim(v_user_email)) THEN
    RAISE EXCEPTION 'Email mismatch - use the invited email address' USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1
      FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND s.business_id = v_invite.business_id
  ) THEN
    RAISE EXCEPTION 'Already a member of this business';
  END IF;

  -- Serialize invite acceptances for this business before checking capacity.
  PERFORM 1
    FROM public.businesses b
   WHERE b.id = v_invite.business_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invitation business no longer exists';
  END IF;

  SELECT public.can_add_team_member(v_invite.business_id)
    INTO v_seat_ok;

  IF v_seat_ok IS NOT TRUE THEN
    RAISE EXCEPTION 'Seat limit reached' USING ERRCODE = '55006';
  END IF;

  v_staff_name := COALESCE(
    NULLIF(trim(p_staff_name), ''),
    (SELECT u.raw_user_meta_data->>'full_name' FROM auth.users u WHERE u.id = auth.uid()),
    'Team member'
  );

  INSERT INTO public.staff (
    business_id,
    user_id,
    name,
    full_name,
    email,
    role,
    member_kind,
    onboarding_completed
  )
  VALUES (
    v_invite.business_id,
    auth.uid(),
    v_staff_name,
    v_staff_name,
    v_invite.email,
    CASE
      WHEN v_invite.role IN ('owner', 'admin', 'manager', 'team_lead', 'staff')
      THEN v_invite.role
      ELSE 'staff'
    END,
    CASE
      WHEN v_invite.member_kind IN ('staff', 'consultant', 'vendor', 'expert', 'partner')
      THEN v_invite.member_kind
      ELSE 'staff'
    END,
    TRUE
  )
  RETURNING id INTO v_staff_id;

  UPDATE public.invites
     SET used = TRUE
   WHERE id = v_invite.id
     AND used = FALSE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invite was already accepted';
  END IF;

  RETURN QUERY SELECT
    v_invite.business_id,
    v_staff_id,
    v_invite.role;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.accept_invite(TEXT, TEXT) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.accept_invite(TEXT, TEXT) TO authenticated;

COMMENT ON FUNCTION public.accept_invite(TEXT, TEXT) IS
  'Accept an invite only for the authenticated invited email; locks the invite and business, rechecks the plan seat limit, and creates one staff membership.';

COMMIT;
