-- Final-order invitation authorization closure.
--
-- zz_rpc_role_authorization_closure.sql is lexically later than timestamped
-- migrations and redefines create_invite. Its implementation retained the
-- owner/admin/manager membership gate but omitted the manager-specific
-- restriction on issuing elevated invitations. This final additive migration
-- reasserts the canonical rule after every earlier function override.
--
-- Managers may invite team_lead/staff, but only owners/admins may issue admin
-- invitations. Role/member-kind values are normalized and validated, seats
-- remain enforced server-side, and invitation acceptance rechecks the seat
-- count under a per-business advisory lock in the preceding migration.

BEGIN;

CREATE OR REPLACE FUNCTION public.create_invite(
  p_email text,
  p_role text DEFAULT 'staff',
  p_member_kind text DEFAULT 'staff',
  p_business_id uuid DEFAULT NULL,
  p_expires_days integer DEFAULT 7
)
RETURNS TABLE(
  p_token text,
  p_join_url text,
  p_business_name text,
  p_seat_available boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
  v_inviter public.staff%ROWTYPE;
  v_seat_ok boolean;
  v_token text;
  v_role text := lower(btrim(p_role));
  v_kind text := lower(btrim(p_member_kind));
  v_days integer;
BEGIN
  SELECT * INTO v_inviter
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND COALESCE(s.is_active, s.active, true)
   LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only active business members can send invites.'
      USING ERRCODE='42501';
  END IF;

  v_business_id := COALESCE(p_business_id, v_inviter.business_id);

  IF v_inviter.business_id IS DISTINCT FROM v_business_id
     OR v_inviter.role NOT IN ('owner','admin','manager')
     OR NOT public.has_business_role(
       v_business_id,
       ARRAY['owner','admin','manager']
     ) THEN
    RAISE EXCEPTION 'Not authorized to invite to this business.'
      USING ERRCODE='42501';
  END IF;

  IF p_email IS NULL OR btrim(p_email) = '' THEN
    RAISE EXCEPTION 'Invitee email is required' USING ERRCODE='23502';
  END IF;

  IF v_role IS NULL OR v_role NOT IN ('admin','manager','team_lead','staff') THEN
    RAISE EXCEPTION 'Invalid or non-invitable staff role.'
      USING ERRCODE='23514';
  END IF;

  IF v_kind IS NULL OR v_kind NOT IN ('staff','consultant','vendor','expert','partner') THEN
    RAISE EXCEPTION 'Invalid or non-invitable member kind.'
      USING ERRCODE='23514';
  END IF;

  IF v_inviter.role = 'manager' AND v_role IN ('admin','manager') THEN
    RAISE EXCEPTION 'Managers cannot grant elevated administrative roles.'
      USING ERRCODE='42501';
  END IF;

  IF v_inviter.role = 'admin' AND v_role = 'owner' THEN
    RAISE EXCEPTION 'Owner role cannot be granted by invitation.'
      USING ERRCODE='42501';
  END IF;

  v_days := LEAST(GREATEST(COALESCE(p_expires_days, 7), 1), 30);

  SELECT public.can_add_team_member(v_business_id) INTO v_seat_ok;
  IF v_seat_ok IS NOT TRUE THEN
    RETURN QUERY SELECT NULL::text, NULL::text, NULL::text, FALSE;
    RETURN;
  END IF;

  IF EXISTS (
    SELECT 1
      FROM public.invites i
     WHERE i.business_id = v_business_id
       AND i.email = lower(btrim(p_email))
       AND i.used = false
       AND (i.expires_at IS NULL OR i.expires_at > now())
  ) THEN
    RAISE EXCEPTION 'A pending invite already exists for this email.'
      USING ERRCODE='23505';
  END IF;

  v_token := encode(gen_random_bytes(32), 'hex');

  INSERT INTO public.invites(
    business_id, email, role, member_kind, token, created_by, expires_at
  )
  VALUES (
    v_business_id,
    lower(btrim(p_email)),
    v_role,
    v_kind,
    v_token,
    v_inviter.id,
    now() + (v_days || ' days')::interval
  );

  RETURN QUERY
    SELECT v_token,
           '/join/' || v_token,
           (SELECT b.name FROM public.businesses b WHERE b.id = v_business_id),
           TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_invite(text,text,text,uuid,integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_invite(text,text,text,uuid,integer) TO authenticated;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_invite(text,text,text,uuid,integer)'::regprocedure
  ) INTO v_definition;

  IF position('Managers cannot grant elevated administrative roles.' IN v_definition) = 0
     OR position('can_add_team_member' IN v_definition) = 0
     OR position('has_business_role' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Final create_invite definition is missing its authorization or seat gates';
  END IF;
END;
$verify$;

COMMIT;
