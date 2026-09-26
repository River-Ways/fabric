-- Stage 1: durable native Avenize Meeting attendance evidence + reconnect recovery.
-- Additive/idempotent. Keeps meeting_participants as the participant record and
-- meeting_participant_events as the append-only evidence trail.

CREATE OR REPLACE FUNCTION public.record_meeting_join_attempt(
  p_meeting_id UUID,
  p_guest_token TEXT DEFAULT NULL
)
RETURNS TABLE(participant_id UUID, authorized BOOLEAN)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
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

REVOKE ALL ON FUNCTION public.record_meeting_join_attempt(UUID,TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_meeting_join_attempt(UUID,TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.record_meeting_participant_event(
  p_meeting_id UUID,
  p_participant_id UUID,
  p_event_type TEXT,
  p_metadata JSONB DEFAULT '{}'::JSONB
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_staff RECORD;
  v_participant RECORD;
  v_elapsed INT;
BEGIN
  IF p_event_type NOT IN ('disconnected','connection_restored','muted','unmuted') THEN
    RAISE EXCEPTION 'Unsupported participant event';
  END IF;

  SELECT m.business_id INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  SELECT * INTO v_participant
  FROM public.meeting_participants
  WHERE id = p_participant_id
    AND meeting_id = p_meeting_id;

  IF v_business_id IS NULL OR v_participant.id IS NULL THEN
    RETURN false;
  END IF;

  SELECT * INTO v_staff
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RETURN false;
  END IF;

  IF v_participant.user_id IS DISTINCT FROM auth.uid()
     AND v_staff.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF p_event_type = 'disconnected' AND v_participant.joined_at IS NOT NULL
     AND v_participant.left_at IS NULL THEN
    v_elapsed := GREATEST(0, EXTRACT(EPOCH FROM (NOW() - v_participant.joined_at))::INT);
    UPDATE public.meeting_participants
    SET status = 'disconnected',
        left_at = NOW(),
        total_seconds = COALESCE(total_seconds,0) + v_elapsed,
        updated_at = NOW()
    WHERE id = p_participant_id;
  ELSIF p_event_type = 'connection_restored' THEN
    UPDATE public.meeting_participants
    SET status = 'joined',
        updated_at = NOW()
    WHERE id = p_participant_id;
  END IF;

  INSERT INTO public.meeting_participant_events (
    meeting_id, participant_id, event_type, occurred_at, metadata
  )
  VALUES (
    p_meeting_id, p_participant_id, p_event_type, NOW(),
    COALESCE(p_metadata,'{}'::JSONB)
  );

  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.record_meeting_participant_event(UUID,UUID,TEXT,JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_meeting_participant_event(UUID,UUID,TEXT,JSONB) TO authenticated;

-- Replace the join writer so reconnects preserve accumulated attendance time.
CREATE OR REPLACE FUNCTION public.join_meeting(
  p_meeting_id UUID,
  p_guest_token TEXT DEFAULT NULL
)
RETURNS TABLE(participant_id UUID, authorized BOOLEAN)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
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

REVOKE ALL ON FUNCTION public.join_meeting(UUID,TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_meeting(UUID,TEXT) TO authenticated;

-- Leave closes only the current session and preserves prior connected time.
CREATE OR REPLACE FUNCTION public.leave_meeting(
  p_meeting_id UUID,
  p_participant_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_part RECORD;
  v_staff RECORD;
  v_elapsed INT := 0;
BEGIN
  SELECT business_id INTO v_business_id
  FROM public.meetings
  WHERE id = p_meeting_id;

  IF v_business_id IS NULL THEN RETURN false; END IF;

  SELECT * INTO v_part
  FROM public.meeting_participants
  WHERE id = p_participant_id AND meeting_id = p_meeting_id;

  IF v_part.id IS NULL THEN RETURN false; END IF;

  SELECT * INTO v_staff
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_staff.id IS NULL THEN RETURN false; END IF;

  IF v_part.user_id IS DISTINCT FROM auth.uid()
     AND v_staff.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF v_part.left_at IS NOT NULL AND v_part.status <> 'joined' THEN
    RETURN true;
  END IF;

  IF v_part.joined_at IS NOT NULL THEN
    v_elapsed := GREATEST(0, EXTRACT(EPOCH FROM (NOW() - v_part.joined_at))::INT);
  END IF;

  UPDATE public.meeting_participants
  SET status = 'left',
      left_at = NOW(),
      total_seconds = COALESCE(total_seconds,0) + v_elapsed,
      updated_at = NOW()
  WHERE id = p_participant_id
    AND meeting_id = p_meeting_id;

  INSERT INTO public.meeting_participant_events (
    meeting_id, participant_id, event_type, metadata
  )
  VALUES (
    p_meeting_id, p_participant_id, 'left',
    jsonb_build_object('source','native_avenize_meeting')
  );

  RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.leave_meeting(UUID,UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.leave_meeting(UUID,UUID) TO authenticated;

-- Keep the production contract inventory aligned with the new RPCs.
COMMENT ON FUNCTION public.record_meeting_join_attempt(UUID,TEXT)
IS 'Stage 1 attendance evidence: records a durable join attempt before media connection.';
COMMENT ON FUNCTION public.record_meeting_participant_event(UUID,UUID,TEXT,JSONB)
IS 'Stage 1 attendance evidence: records durable connection state changes.';
