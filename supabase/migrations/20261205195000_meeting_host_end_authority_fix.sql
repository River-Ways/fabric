-- Restore the host-authoritative meeting end RPC against the canonical
-- meetings lifecycle columns. Older shadow definitions referenced started_at /
-- ended_at / recording_paused_at, which are not part of the canonical schema.
BEGIN;

CREATE OR REPLACE FUNCTION public.end_meeting(p_meeting_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_actor_staff_id UUID;
  v_actual_start TIMESTAMPTZ;
  v_status TEXT;
  v_now TIMESTAMPTZ := NOW();
BEGIN
  SELECT
    m.business_id,
    COALESCE(m.created_by, m.staff_id),
    m.actual_start,
    m.status
  INTO
    v_business_id,
    v_host_staff_id,
    v_actual_start,
    v_status
  FROM public.meetings AS m
  WHERE m.id = p_meeting_id
  FOR UPDATE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found';
  END IF;

  SELECT s.id
  INTO v_actor_staff_id
  FROM public.get_current_staff() AS s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_actor_staff_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized to end this meeting';
  END IF;

  IF v_host_staff_id IS NULL OR v_actor_staff_id <> v_host_staff_id THEN
    RAISE EXCEPTION 'Only the meeting host can end this meeting';
  END IF;

  IF v_status = 'completed' THEN
    RETURN TRUE;
  END IF;

  UPDATE public.meetings
  SET
    status = 'completed',
    actual_end = COALESCE(actual_end, v_now),
    duration_seconds = CASE
      WHEN v_actual_start IS NOT NULL
        THEN GREATEST(0, EXTRACT(EPOCH FROM (v_now - v_actual_start))::INTEGER)
      ELSE duration_seconds
    END,
    recording_status = CASE
      WHEN recording_status = 'recording' THEN 'paused'
      ELSE recording_status
    END
  WHERE id = p_meeting_id
    AND business_id = v_business_id;

  UPDATE public.meeting_participants
  SET
    status = 'left',
    left_at = COALESCE(left_at, v_now),
    total_seconds = CASE
      WHEN joined_at IS NOT NULL
        THEN GREATEST(0, EXTRACT(EPOCH FROM (v_now - joined_at))::INTEGER)
      ELSE total_seconds
    END
  WHERE meeting_id = p_meeting_id
    AND status = 'joined';

  PERFORM public.emit_business_event(
    p_business_id := v_business_id,
    p_event_type := 'meeting_ended',
    p_entity_type := 'meeting',
    p_entity_id := p_meeting_id,
    p_payload := jsonb_build_object('meeting_id', p_meeting_id),
    p_actor_id := v_actor_staff_id,
    p_source := 'system'
  );

  RETURN TRUE;
END;
$$;

REVOKE ALL ON FUNCTION public.end_meeting(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.end_meeting(UUID) TO authenticated;

COMMENT ON FUNCTION public.end_meeting(UUID) IS
  'End a meeting for its host only. Uses actual_start/actual_end, pauses active recording state, closes joined participants and emits a business event. Idempotent.';

COMMIT;
