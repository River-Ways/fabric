-- Meeting lifecycle transitions are host-controlled. Participant departure
-- must be self-service. Guest departure uses a token-bound RPC.
CREATE OR REPLACE FUNCTION public.start_meeting(p_meeting_id UUID)
RETURNS TABLE(live BOOLEAN)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_actor_staff_id UUID;
  v_status TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT m.business_id, m.staff_id, m.status
    INTO v_business_id, v_host_staff_id, v_status
  FROM public.meetings m
  WHERE m.id = p_meeting_id
  FOR UPDATE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT s.id INTO v_actor_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_actor_staff_id IS NULL OR v_actor_staff_id <> v_host_staff_id THEN
    RAISE EXCEPTION 'Only the meeting host can start this meeting' USING ERRCODE = '42501';
  END IF;

  IF v_status = 'live' THEN
    RETURN QUERY SELECT TRUE;
    RETURN;
  END IF;
  IF v_status NOT IN ('scheduled', 'starting') THEN
    RAISE EXCEPTION 'Meeting cannot be started from status %', v_status USING ERRCODE = '55000';
  END IF;

  UPDATE public.meetings
  SET status = 'live', actual_start = COALESCE(actual_start, NOW()), updated_at = NOW()
  WHERE id = p_meeting_id;

  PERFORM public.emit_business_event(
    v_business_id, v_actor_staff_id, 'meeting_started',
    jsonb_build_object('meeting_id', p_meeting_id)
  );

  RETURN QUERY SELECT TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.end_meeting(p_meeting_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_actor_staff_id UUID;
  v_actual_start TIMESTAMPTZ;
  v_status TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT m.business_id, m.staff_id, m.actual_start, m.status
    INTO v_business_id, v_host_staff_id, v_actual_start, v_status
  FROM public.meetings m
  WHERE m.id = p_meeting_id
  FOR UPDATE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT s.id INTO v_actor_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_actor_staff_id IS NULL OR v_actor_staff_id <> v_host_staff_id THEN
    RAISE EXCEPTION 'Only the meeting host can end this meeting' USING ERRCODE = '42501';
  END IF;

  IF v_status = 'completed' THEN
    RETURN TRUE;
  END IF;
  IF v_status = 'cancelled' THEN
    RAISE EXCEPTION 'A cancelled meeting cannot be completed' USING ERRCODE = '55000';
  END IF;

  UPDATE public.meetings
  SET status = 'completed',
      actual_end = NOW(),
      duration_seconds = CASE
        WHEN v_actual_start IS NOT NULL
        THEN GREATEST(0, EXTRACT(EPOCH FROM (NOW() - v_actual_start))::INT)
        ELSE NULL
      END,
      updated_at = NOW()
  WHERE id = p_meeting_id;

  UPDATE public.meeting_participants
  SET status = 'left',
      left_at = COALESCE(left_at, NOW()),
      total_seconds = CASE
        WHEN joined_at IS NULL THEN total_seconds
        ELSE GREATEST(0, EXTRACT(EPOCH FROM (NOW() - joined_at))::INT)
      END
  WHERE meeting_id = p_meeting_id AND status = 'joined';

  PERFORM public.emit_business_event(
    v_business_id, v_actor_staff_id, 'meeting_ended',
    jsonb_build_object('meeting_id', p_meeting_id)
  );

  RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.leave_meeting(
  p_meeting_id UUID,
  p_participant_id UUID
) RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_participant_staff_id UUID;
  v_participant_user_id UUID;
  v_guest_token TEXT;
  v_joined_at TIMESTAMPTZ;
  v_actor_staff_id UUID;
  v_left_at TIMESTAMPTZ;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required. Guests must use leave_meeting_guest.' USING ERRCODE = '42501';
  END IF;

  SELECT m.business_id INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT mp.staff_id, mp.user_id, mp.guest_token, mp.joined_at, mp.left_at
    INTO v_participant_staff_id, v_participant_user_id, v_guest_token, v_joined_at, v_left_at
  FROM public.meeting_participants mp
  WHERE mp.id = p_participant_id AND mp.meeting_id = p_meeting_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  IF v_guest_token IS NOT NULL THEN
    RAISE EXCEPTION 'Guest participants must use leave_meeting_guest' USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_actor_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF NOT (
    (v_participant_user_id IS NOT NULL AND v_participant_user_id = auth.uid())
    OR
    (v_actor_staff_id IS NOT NULL AND v_participant_staff_id = v_actor_staff_id)
  ) THEN
    RAISE EXCEPTION 'A participant can only leave their own meeting attendance' USING ERRCODE = '42501';
  END IF;

  IF v_joined_at IS NULL OR v_left_at IS NOT NULL THEN
    RETURN TRUE;
  END IF;

  UPDATE public.meeting_participants
  SET status = 'left',
      left_at = NOW(),
      total_seconds = GREATEST(0, EXTRACT(EPOCH FROM (NOW() - joined_at))::INT)
  WHERE id = p_participant_id;

  INSERT INTO public.meeting_participant_events (meeting_id, participant_id, event_type)
  VALUES (p_meeting_id, p_participant_id, 'left');

  RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.leave_meeting_guest(
  p_meeting_id UUID,
  p_participant_id UUID,
  p_guest_token TEXT
) RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_joined_at TIMESTAMPTZ;
  v_left_at TIMESTAMPTZ;
BEGIN
  IF p_guest_token IS NULL OR length(p_guest_token) < 32 THEN
    RETURN FALSE;
  END IF;

  SELECT mp.joined_at, mp.left_at
    INTO v_joined_at, v_left_at
  FROM public.meeting_participants mp
  WHERE mp.id = p_participant_id
    AND mp.meeting_id = p_meeting_id
    AND mp.guest_token = p_guest_token
    AND mp.staff_id IS NULL
    AND mp.user_id IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;
  IF v_joined_at IS NULL OR v_left_at IS NOT NULL THEN
    RETURN TRUE;
  END IF;

  UPDATE public.meeting_participants
  SET status = 'left',
      left_at = NOW(),
      total_seconds = GREATEST(0, EXTRACT(EPOCH FROM (NOW() - joined_at))::INT)
  WHERE id = p_participant_id;

  INSERT INTO public.meeting_participant_events (meeting_id, participant_id, event_type)
  VALUES (p_meeting_id, p_participant_id, 'left');

  RETURN TRUE;
END;
$$;

REVOKE ALL ON FUNCTION public.start_meeting(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_meeting(UUID) TO authenticated;
REVOKE ALL ON FUNCTION public.end_meeting(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.end_meeting(UUID) TO authenticated;
REVOKE ALL ON FUNCTION public.leave_meeting(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.leave_meeting(UUID, UUID) TO authenticated;
REVOKE ALL ON FUNCTION public.leave_meeting_guest(UUID, UUID, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.leave_meeting_guest(UUID, UUID, TEXT) TO anon, authenticated;

DO $verify$
DECLARE
  v_start TEXT;
  v_end TEXT;
  v_leave TEXT;
  v_guest TEXT;
BEGIN
  SELECT pg_get_functiondef('public.start_meeting(uuid)'::regprocedure) INTO v_start;
  SELECT pg_get_functiondef('public.end_meeting(uuid)'::regprocedure) INTO v_end;
  SELECT pg_get_functiondef('public.leave_meeting(uuid,uuid)'::regprocedure) INTO v_leave;
  SELECT pg_get_functiondef('public.leave_meeting_guest(uuid,uuid,text)'::regprocedure) INTO v_guest;

  IF position('V_ACTOR_STAFF_ID <> V_HOST_STAFF_ID' IN upper(v_start)) = 0
     OR position('V_ACTOR_STAFF_ID <> V_HOST_STAFF_ID' IN upper(v_end)) = 0 THEN
    RAISE EXCEPTION 'Meeting start/end RPCs must require the host identity';
  END IF;
  IF position('V_PARTICIPANT_USER_ID = AUTH.UID()' IN upper(v_leave)) = 0
     OR position('V_PARTICIPANT_STAFF_ID = V_ACTOR_STAFF_ID' IN upper(v_leave)) = 0 THEN
    RAISE EXCEPTION 'Meeting leave RPC must require participant self-identity';
  END IF;
  IF position('MP.GUEST_TOKEN = P_GUEST_TOKEN' IN upper(v_guest)) = 0 THEN
    RAISE EXCEPTION 'Guest leave RPC must validate the participant token';
  END IF;
END
$verify$;

COMMENT ON FUNCTION public.start_meeting(UUID) IS
  'Start a meeting only as its authenticated host. Locks the meeting and preserves idempotency.';
COMMENT ON FUNCTION public.end_meeting(UUID) IS
  'End a meeting only as its authenticated host. Preserves participant attendance evidence.';
COMMENT ON FUNCTION public.leave_meeting(UUID, UUID) IS
  'Leave only the authenticated caller own internal meeting participation.';
COMMENT ON FUNCTION public.leave_meeting_guest(UUID, UUID, TEXT) IS
  'Leave a guest meeting participation only with its unique bearer token.';
