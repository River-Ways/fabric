-- Atomically invite a same-business staff member and append invitation evidence.
-- This closes the gap where the client wrote meeting_participants directly but
-- never recorded the corresponding meeting_participant_events row.
CREATE OR REPLACE FUNCTION public.invite_meeting_participant(
  p_meeting_id UUID,
  p_staff_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id UUID;
  v_actor_id UUID;
  v_actor_role TEXT;
  v_existing_id UUID;
  v_existing_status TEXT;
  v_participant_id UUID;
  v_target_business_id UUID;
BEGIN
  SELECT m.business_id, m.staff_id
    INTO v_business_id, v_actor_id
    FROM public.meetings m
   WHERE m.id = p_meeting_id
   FOR UPDATE;

  IF v_business_id IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT s.id, s.role
    INTO v_actor_id, v_actor_role
    FROM public.get_current_staff() s
   WHERE s.business_id = v_business_id
   LIMIT 1;

  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Not a member of this business' USING ERRCODE = '42501';
  END IF;

  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager')
     AND NOT EXISTS (
       SELECT 1 FROM public.meetings m
        WHERE m.id = p_meeting_id
          AND (m.staff_id = v_actor_id OR m.created_by = v_actor_id)
     ) THEN
    RAISE EXCEPTION 'Not authorized to invite meeting participants' USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_target_business_id
    FROM public.staff s
   WHERE s.id = p_staff_id;

  IF v_target_business_id IS DISTINCT FROM v_business_id THEN
    RAISE EXCEPTION 'Participant must belong to the meeting business' USING ERRCODE = '42501';
  END IF;

  SELECT mp.id, mp.status
    INTO v_existing_id, v_existing_status
    FROM public.meeting_participants mp
   WHERE mp.meeting_id = p_meeting_id
     AND mp.staff_id = p_staff_id
   FOR UPDATE;

  IF v_existing_id IS NULL THEN
    INSERT INTO public.meeting_participants (
      meeting_id, staff_id, role, status, invited_at
    ) VALUES (
      p_meeting_id, p_staff_id, 'participant', 'invited', NOW()
    )
    RETURNING id INTO v_participant_id;

    INSERT INTO public.meeting_participant_events (meeting_id, participant_id, event_type, metadata)
    VALUES (p_meeting_id, v_participant_id, 'invited',
            jsonb_build_object('source', 'meeting_scheduler'));
  ELSIF v_existing_status NOT IN ('invited', 'joined') THEN
    UPDATE public.meeting_participants
       SET status = 'invited', invited_at = NOW(), left_at = NULL, updated_at = NOW()
     WHERE id = v_existing_id;

    INSERT INTO public.meeting_participant_events (meeting_id, participant_id, event_type, metadata)
    VALUES (p_meeting_id, v_existing_id, 'invited',
            jsonb_build_object('source', 'meeting_scheduler', 'reinvited', true));
  END IF;

  RETURN TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.invite_meeting_participant(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.invite_meeting_participant(UUID, UUID) TO authenticated, service_role;
