-- Resolve invite and member-kind authority in the explicitly requested business.
--
-- Both RPCs previously selected an arbitrary active staff row for auth.uid()
-- with LIMIT 1, then used that row's business_id to scope the target. This made
-- valid multi-business actions nondeterministic and allowed omitted invite
-- business IDs to select an arbitrary home business.
--
-- Explicit target-business membership is now required. When an invite caller
-- omits p_business_id, it is accepted only if exactly one active direct
-- membership exists. Duplicate actor memberships fail closed.

BEGIN;

CREATE OR REPLACE FUNCTION public.create_invite(
  p_email text,
  p_role text DEFAULT 'staff',
  p_member_kind text DEFAULT 'staff',
  p_business_id uuid DEFAULT NULL,
  p_expires_days integer DEFAULT 7
) RETURNS TABLE(
  p_token text,
  p_join_url text,
  p_business_name text,
  p_seat_available boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_business_id uuid;
  v_inviter public.staff%ROWTYPE;
  v_membership_count integer;
  v_seat_ok boolean;
  v_token text;
  v_role text := lower(btrim(p_role));
  v_kind text := lower(btrim(p_member_kind));
  v_days integer;
BEGIN
  IF p_business_id IS NULL THEN
    SELECT count(*) INTO v_membership_count
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true);

    IF v_membership_count = 0 THEN
      RAISE EXCEPTION 'Only active business members can send invites.' USING ERRCODE='42501';
    END IF;
    IF v_membership_count <> 1 THEN
      RAISE EXCEPTION 'Business id is required for multi-business users.' USING ERRCODE='22023';
    END IF;

    SELECT s.business_id INTO v_business_id
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
    LIMIT 1;
  ELSE
    v_business_id := p_business_id;
  END IF;

  SELECT count(*) INTO v_membership_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_membership_count = 0 THEN
    RAISE EXCEPTION 'Not authorized to invite to this business.' USING ERRCODE='42501';
  END IF;
  IF v_membership_count <> 1 THEN
    RAISE EXCEPTION 'Ambiguous actor membership in target business.' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_inviter
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_inviter.id IS NULL OR v_inviter.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized to invite to this business.' USING ERRCODE='42501';
  END IF;

  IF p_email IS NULL OR btrim(p_email) = '' THEN
    RAISE EXCEPTION 'Invitee email is required' USING ERRCODE='23502';
  END IF;
  IF v_role IS NULL OR v_role NOT IN ('admin','manager','team_lead','staff') THEN
    RAISE EXCEPTION 'Invalid role. Allowed: admin, manager, team_lead, staff.' USING ERRCODE='23514';
  END IF;
  IF v_kind IS NULL OR v_kind NOT IN ('staff','consultant','vendor','expert','partner') THEN
    RAISE EXCEPTION 'Invalid member kind. Allowed: staff, consultant, vendor, expert, partner.' USING ERRCODE='23514';
  END IF;
  IF v_inviter.role = 'manager' AND v_role IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Managers cannot grant elevated administrative roles.' USING ERRCODE='42501';
  END IF;
  IF v_inviter.role = 'admin' AND v_role = 'owner' THEN
    RAISE EXCEPTION 'Owner role cannot be granted by invite.' USING ERRCODE='42501';
  END IF;

  v_days := LEAST(GREATEST(COALESCE(p_expires_days, 7), 1), 30);
  SELECT public.can_add_team_member(v_business_id) INTO v_seat_ok;
  IF v_seat_ok IS NOT TRUE THEN
    RETURN QUERY SELECT NULL::text, NULL::text, NULL::text, false;
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.invites i
    WHERE i.business_id = v_business_id
      AND i.email = lower(btrim(p_email))
      AND i.used = false
      AND (i.expires_at IS NULL OR i.expires_at > now())
  ) THEN
    RAISE EXCEPTION 'A pending invite already exists for this email.' USING ERRCODE='23505';
  END IF;

  v_token := encode(gen_random_bytes(32), 'hex');
  INSERT INTO public.invites(
    business_id, email, role, member_kind, token, created_by, expires_at
  ) VALUES (
    v_business_id, lower(btrim(p_email)), v_role, v_kind, v_token,
    v_inviter.id, now() + (v_days || ' days')::interval
  );

  RETURN QUERY SELECT
    v_token,
    '/join/' || v_token,
    (SELECT b.name FROM public.businesses b WHERE b.id = v_business_id),
    true;
END;
$function$;

CREATE OR REPLACE FUNCTION public.set_member_kind(
  p_staff_id uuid,
  p_member_kind text
) RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
DECLARE
  v_caller public.staff%ROWTYPE;
  v_target public.staff%ROWTYPE;
  v_target_business_id uuid;
  v_actor_count integer;
BEGIN
  IF p_member_kind IS NULL
     OR p_member_kind NOT IN ('owner','staff','consultant','vendor','expert','partner') THEN
    RAISE EXCEPTION 'Invalid member kind.' USING ERRCODE='23514';
  END IF;

  SELECT s.business_id INTO v_target_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id;

  IF v_target_business_id IS NULL THEN
    RAISE EXCEPTION 'Member not found in your business.' USING ERRCODE='42501';
  END IF;

  -- Serialize owner-kind changes per business so concurrent transactions
  -- cannot both remove each other's last active-owner designation.
  PERFORM 1 FROM public.businesses b
  WHERE b.id = v_target_business_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Member not found in your business.' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business.' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_caller
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_caller.id IS NULL OR v_caller.role NOT IN ('owner','admin') THEN
    RAISE EXCEPTION 'Only owners/admins can change a member kind.' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_target
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.business_id = v_target_business_id
  FOR UPDATE;

  IF v_target.id IS NULL THEN
    RAISE EXCEPTION 'Member not found in your business.' USING ERRCODE='42501';
  END IF;
  IF p_member_kind = 'owner' AND v_caller.role <> 'owner' THEN
    RAISE EXCEPTION 'Only an owner can grant owner member kind.' USING ERRCODE='42501';
  END IF;
  IF v_target.member_kind = 'owner'
     AND p_member_kind <> 'owner'
     AND v_caller.role <> 'owner' THEN
    RAISE EXCEPTION 'Only an owner can remove owner member kind.' USING ERRCODE='42501';
  END IF;
  IF p_member_kind <> 'owner'
     AND v_target.member_kind = 'owner'
     AND NOT EXISTS (
       SELECT 1 FROM public.staff s
       WHERE s.business_id = v_target_business_id
         AND s.member_kind = 'owner'
         AND s.id <> p_staff_id
         AND COALESCE(s.is_active, true)
         AND COALESCE(s.active, true)
     ) THEN
    RAISE EXCEPTION 'A business must always have at least one active owner.' USING ERRCODE='23514';
  END IF;

  UPDATE public.staff
  SET member_kind = p_member_kind, updated_at = now()
  WHERE id = p_staff_id
    AND business_id = v_target_business_id;

  RETURN TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_invite(text,text,text,uuid,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_invite(text,text,text,uuid,integer) TO authenticated;
REVOKE ALL ON FUNCTION public.set_member_kind(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_member_kind(uuid,text) TO authenticated;

DO $verify$
DECLARE
  v_invite text;
  v_member_kind text;
BEGIN
  SELECT pg_get_functiondef('public.create_invite(text,text,text,uuid,integer)'::regprocedure)
    INTO v_invite;
  SELECT pg_get_functiondef('public.set_member_kind(uuid,text)'::regprocedure)
    INTO v_member_kind;

  IF position('S.BUSINESS_ID = V_BUSINESS_ID' IN upper(v_invite)) = 0
     OR position('V_MEMBERSHIP_COUNT <> 1' IN upper(v_invite)) = 0 THEN
    RAISE EXCEPTION 'create_invite is not scoped to an explicit, unique business membership';
  END IF;
  IF position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_member_kind)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_member_kind)) = 0 THEN
    RAISE EXCEPTION 'set_member_kind is not scoped to a unique target-business membership';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.create_invite(text,text,text,uuid,integer)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.set_member_kind(uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.create_invite(text,text,text,uuid,integer)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.set_member_kind(uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated invite/member-kind execute grants were lost';
  END IF;
END
$verify$;

COMMIT;
