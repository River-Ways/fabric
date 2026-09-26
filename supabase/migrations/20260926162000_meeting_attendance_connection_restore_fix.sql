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
  FROM public.meetings m WHERE m.id = p_meeting_id;

  SELECT * INTO v_participant
  FROM public.meeting_participants
  WHERE id = p_participant_id AND meeting_id = p_meeting_id;

  IF v_business_id IS NULL OR v_participant.id IS NULL THEN RETURN false; END IF;

  SELECT * INTO v_staff
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id LIMIT 1;

  IF v_staff.id IS NULL THEN RETURN false; END IF;

  IF v_participant.user_id IS DISTINCT FROM auth.uid()
     AND v_staff.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF p_event_type = 'disconnected'
     AND v_participant.joined_at IS NOT NULL
     AND v_participant.left_at IS NULL THEN
    v_elapsed := GREATEST(0, EXTRACT(EPOCH FROM (NOW() - v_participant.joined_at))::INT);
    UPDATE public.meeting_participants
    SET status = 'disconnected',
        left_at = NOW(),
        total_seconds = COALESCE(total_seconds,0) + v_elapsed,
        updated_at = NOW()
    WHERE id = p_participant_id;
  END IF;

  -- connection_restored is evidence only. join_meeting owns the actual
  -- reconnect state transition and starts a fresh attendance segment.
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

-- Stage 1 prerequisite: canonical internal participant identity.
-- join/attempt RPCs are idempotent on (meeting_id, staff_id).
CREATE UNIQUE INDEX IF NOT EXISTS meeting_participants_meeting_staff_key
  ON public.meeting_participants(meeting_id, staff_id)
  WHERE staff_id IS NOT NULL;

ALTER TABLE public.meeting_participant_events
  DROP CONSTRAINT IF EXISTS meeting_participant_events_event_type_check;

ALTER TABLE public.meeting_participant_events
  ADD CONSTRAINT meeting_participant_events_event_type_check
  CHECK (
    event_type = ANY (ARRAY[
      'invited','join_attempt','joined','left','rejoined','disconnected',
      'connection_restored','removed','muted','unmuted','camera_on','camera_off',
      'screen_share_started','screen_share_stopped','hand_raised','hand_lowered'
    ])
  );

ALTER TABLE public.meeting_participants
  DROP CONSTRAINT IF EXISTS meeting_participants_status_check;

ALTER TABLE public.meeting_participants
  ADD CONSTRAINT meeting_participants_status_check
  CHECK (
    status = ANY (ARRAY[
      'invited','joined','left','disconnected','removed','declined','no_show'
    ])
  );