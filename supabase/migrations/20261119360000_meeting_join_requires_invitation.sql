-- Joining a meeting must not create an invitation for an arbitrary
-- tenant member. The host or an existing invitee may join; a removed or
-- declined participant cannot re-enter without a new host invitation.

CREATE OR REPLACE FUNCTION public.record_meeting_join_attempt(
  p_meeting_id UUID,
  p_guest_token TEXT DEFAULT NULL
)
RETURNS TABLE(participant_id UUID, authorized BOOLEAN)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_staff_id UUID;
  v_participant_id UUID;
BEGIN
  SELECT m.business_id, m.staff_id
    INTO v_business_id, v_host_staff_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  IF v_business_id IS NULL THEN
    RETURN QUERY SELECT NULL::UUID, FALSE;
    RETURN;
  END IF;

  IF p_guest_token IS NULL AND NOT public.can_access_meeting(p_meeting_id) THEN
    RETURN QUERY SELECT NULL::UUID, FALSE;
    RETURN;
  ELSIF p_guest_token IS NOT NULL AND EXISTS (
    SELECT 1 FROM public.meetings m WHERE m.id = p_meeting_id AND m.visibility = 'private'
  ) THEN
    RETURN QUERY SELECT NULL::UUID, FALSE;
    RETURN;
  END IF;

  IF p_guest_token IS NOT NULL THEN
    SELECT mp.id INTO v_participant_id
    FROM public.meeting_participants mp
    WHERE mp.meeting_id = p_meeting_id
      AND mp.guest_token = p_guest_token
      AND mp.status IN ('invited','joined','left','disconnected')
    LIMIT 1;
    IF v_participant_id IS NULL THEN
      RETURN QUERY SELECT NULL::UUID, FALSE;
      RETURN;
    END IF;
  ELSE
    IF auth.uid() IS NULL THEN
      RETURN QUERY SELECT NULL::UUID, FALSE;
      RETURN;
    END IF;
    SELECT s.id INTO v_staff_id
    FROM public.get_current_staff() s
    WHERE s.business_id = v_business_id
    LIMIT 1;
    IF v_staff_id IS NULL THEN
      RETURN QUERY SELECT NULL::UUID, FALSE;
      RETURN;
    END IF;

    SELECT mp.id INTO v_participant_id
    FROM public.meeting_participants mp
    WHERE mp.meeting_id = p_meeting_id
      AND mp.staff_id = v_staff_id
      AND mp.status IN ('invited','joined','left','disconnected')
    LIMIT 1;

    IF v_participant_id IS NULL AND v_staff_id = v_host_staff_id THEN
      INSERT INTO public.meeting_participants (
        meeting_id, staff_id, user_id, role, status, invited_at
      )
      VALUES (p_meeting_id, v_staff_id, auth.uid(), 'host', 'invited', NOW())
      ON CONFLICT (meeting_id, staff_id) WHERE staff_id IS NOT NULL
      DO UPDATE SET updated_at = NOW()
      RETURNING id INTO v_participant_id;
    END IF;

    IF v_participant_id IS NULL THEN
      RETURN QUERY SELECT NULL::UUID, FALSE;
      RETURN;
    END IF;
  END IF;

  INSERT INTO public.meeting_participant_events (
    meeting_id, participant_id, event_type, metadata
  )
  VALUES (
    p_meeting_id, v_participant_id, 'join_attempt',
    jsonb_build_object('source','native_avenize_meeting')
  );

  RETURN QUERY SELECT v_participant_id, TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.record_meeting_join_attempt(UUID,TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_meeting_join_attempt(UUID,TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.join_meeting(
  p_meeting_id UUID,
  p_guest_token TEXT DEFAULT NULL
)
RETURNS TABLE(participant_id UUID, authorized BOOLEAN)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_staff_id UUID;
  v_participant_id UUID;
  v_previous_status TEXT;
  v_previous_joined_at TIMESTAMPTZ;
  v_total_seconds INT := 0;
  v_is_guest BOOLEAN := p_guest_token IS NOT NULL;
BEGIN
  SELECT m.business_id, m.staff_id
    INTO v_business_id, v_host_staff_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id
  FOR UPDATE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = 'P0002';
  END IF;

  IF (NOT v_is_guest AND NOT public.can_access_meeting(p_meeting_id))
     OR (v_is_guest AND EXISTS (
       SELECT 1 FROM public.meetings m WHERE m.id = p_meeting_id AND m.visibility = 'private'
     )) THEN
    RAISE EXCEPTION 'Meeting visibility does not permit access' USING ERRCODE = '42501';
  END IF;

  IF v_is_guest THEN
    SELECT mp.id, mp.status, mp.joined_at, COALESCE(mp.total_seconds,0)
      INTO v_participant_id, v_previous_status, v_previous_joined_at, v_total_seconds
    FROM public.meeting_participants mp
    WHERE mp.meeting_id = p_meeting_id
      AND mp.guest_token = p_guest_token
      AND mp.status IN ('invited','joined','left','disconnected')
    FOR UPDATE;
    IF v_participant_id IS NULL THEN
      RETURN QUERY SELECT NULL::UUID, FALSE;
      RETURN;
    END IF;
  ELSE
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
    END IF;
    SELECT s.id INTO v_staff_id
    FROM public.get_current_staff() s
    WHERE s.business_id = v_business_id
    LIMIT 1;
    IF v_staff_id IS NULL THEN
      RAISE EXCEPTION 'Not authorized to join this meeting' USING ERRCODE = '42501';
    END IF;

    SELECT mp.id, mp.status, mp.joined_at, COALESCE(mp.total_seconds,0)
      INTO v_participant_id, v_previous_status, v_previous_joined_at, v_total_seconds
    FROM public.meeting_participants mp
    WHERE mp.meeting_id = p_meeting_id
      AND mp.staff_id = v_staff_id
      AND mp.status IN ('invited','joined','left','disconnected')
    FOR UPDATE;

    IF v_participant_id IS NULL AND v_staff_id = v_host_staff_id THEN
      INSERT INTO public.meeting_participants (
        meeting_id, staff_id, user_id, role, status, joined_at
      )
      VALUES (p_meeting_id, v_staff_id, auth.uid(), 'host', 'joined', NOW())
      ON CONFLICT (meeting_id, staff_id) WHERE staff_id IS NOT NULL
      DO UPDATE SET
        status = 'joined', joined_at = NOW(), left_at = NULL,
        updated_at = NOW()
      RETURNING id INTO v_participant_id;
      v_previous_status := 'invited';
    ELSIF v_participant_id IS NULL THEN
      RAISE EXCEPTION 'A host invitation is required to join this meeting'
        USING ERRCODE = '42501';
    ELSE
      IF v_previous_status = 'joined' AND v_previous_joined_at IS NOT NULL THEN
        v_total_seconds := v_total_seconds
          + GREATEST(0, EXTRACT(EPOCH FROM (NOW() - v_previous_joined_at))::INT);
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
      v_total_seconds := v_total_seconds
        + GREATEST(0, EXTRACT(EPOCH FROM (NOW() - v_previous_joined_at))::INT);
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
    p_meeting_id, v_participant_id,
    CASE WHEN v_previous_status IS NULL OR v_previous_status = 'invited'
      THEN 'joined' ELSE 'rejoined' END,
    jsonb_build_object('source','native_avenize_meeting')
  );

  -- Only the authenticated host can start the meeting. A participant or guest
  -- can join the room, but cannot change the meeting's lifecycle state.
  IF NOT v_is_guest AND v_staff_id = v_host_staff_id THEN
    UPDATE public.meetings
    SET status = 'live',
        actual_start = COALESCE(actual_start, NOW()),
        updated_at = NOW()
    WHERE id = p_meeting_id
      AND status IN ('scheduled','starting','in_progress');
  END IF;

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

  RETURN QUERY SELECT v_participant_id, TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.join_meeting(UUID,TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_meeting(UUID,TEXT) TO authenticated;

DO $verify$
DECLARE
  v_join TEXT;
  v_attempt TEXT;
BEGIN
  SELECT pg_get_functiondef('public.join_meeting(uuid,text)'::regprocedure) INTO v_join;
  SELECT pg_get_functiondef('public.record_meeting_join_attempt(uuid,text)'::regprocedure) INTO v_attempt;
  IF position('A HOST INVITATION IS REQUIRED TO JOIN THIS MEETING' IN upper(v_join)) = 0
     OR position('V_STAFF_ID = V_HOST_STAFF_ID' IN upper(v_join)) = 0
     OR position('V_STAFF_ID = V_HOST_STAFF_ID' IN upper(v_attempt)) = 0
     OR position('INSERT INTO PUBLIC.MEETING_PARTICIPANTS' IN upper(v_attempt)) = 0 THEN
    RAISE EXCEPTION 'Meeting join RPCs allow self-invitation or non-host lifecycle start';
  END IF;
END
$verify$;
