-- Route meeting detail edits and cancellation through audited lifecycle RPCs.
-- This preserves the canonical meetings table and prevents the page from
-- directly mutating or hard-deleting lifecycle records.

CREATE OR REPLACE FUNCTION public.update_meeting_details(
  p_meeting_id UUID,
  p_title TEXT,
  p_description TEXT,
  p_date DATE,
  p_start_time TIME,
  p_end_time TIME DEFAULT NULL,
  p_location TEXT DEFAULT NULL,
  p_agenda TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL
)
RETURNS public.meetings
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_meeting public.meetings%ROWTYPE;
  v_actor_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_title IS NULL OR length(btrim(p_title)) = 0
     OR p_date IS NULL OR p_start_time IS NULL THEN
    RAISE EXCEPTION 'Meeting title, date, and start time are required' USING ERRCODE = '22023';
  END IF;

  SELECT m.* INTO v_meeting
  FROM public.meetings m
  WHERE m.id = p_meeting_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT s.id INTO v_actor_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_meeting.business_id
  LIMIT 1;
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized for this meeting' USING ERRCODE = '42501';
  END IF;

  IF v_meeting.status IN ('completed', 'cancelled') THEN
    RAISE EXCEPTION 'A completed or cancelled meeting cannot be edited' USING ERRCODE = '55000';
  END IF;

  UPDATE public.meetings
  SET title = btrim(p_title),
      description = p_description,
      date = p_date,
      start_time = p_start_time,
      end_time = p_end_time,
      scheduled_start = p_date + p_start_time,
      scheduled_end = CASE WHEN p_end_time IS NULL THEN NULL ELSE p_date + p_end_time END,
      location = p_location,
      agenda = p_agenda,
      notes = p_notes,
      updated_at = NOW()
  WHERE id = p_meeting_id
  RETURNING * INTO v_meeting;

  PERFORM public.emit_business_event(
    p_business_id := v_meeting.business_id,
    p_event_type := 'meeting_updated',
    p_entity_type := 'meeting',
    p_entity_id := v_meeting.id,
    p_payload := jsonb_build_object(
      'meeting_id', v_meeting.id,
      'title', v_meeting.title,
      'status', v_meeting.status
    ),
    p_actor_id := v_actor_id,
    p_source := 'staff'
  );

  RETURN v_meeting;
END;
$function$;

CREATE OR REPLACE FUNCTION public.cancel_meeting(p_meeting_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_meeting public.meetings%ROWTYPE;
  v_actor_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT m.* INTO v_meeting
  FROM public.meetings m
  WHERE m.id = p_meeting_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT s.id INTO v_actor_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_meeting.business_id
  LIMIT 1;
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized for this meeting' USING ERRCODE = '42501';
  END IF;

  IF v_meeting.status = 'completed' THEN
    RAISE EXCEPTION 'A completed meeting cannot be cancelled' USING ERRCODE = '55000';
  END IF;
  IF v_meeting.status = 'cancelled' THEN
    RETURN TRUE;
  END IF;

  -- Cancellation is not evidence that the meeting actually ended.
  -- Keep actual_end reserved for the completed-meeting lifecycle.
  UPDATE public.meetings
  SET status = 'cancelled',
      updated_at = NOW()
  WHERE id = p_meeting_id;

  PERFORM public.emit_business_event(
    p_business_id := v_meeting.business_id,
    p_event_type := 'meeting_cancelled',
    p_entity_type := 'meeting',
    p_entity_id := v_meeting.id,
    p_payload := jsonb_build_object('meeting_id', v_meeting.id, 'previous_status', v_meeting.status),
    p_actor_id := v_actor_id,
    p_source := 'staff'
  );

  RETURN TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.update_meeting_details(UUID, TEXT, TEXT, DATE, TIME, TIME, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.update_meeting_details(UUID, TEXT, TEXT, DATE, TIME, TIME, TEXT, TEXT, TEXT) TO authenticated;

REVOKE ALL ON FUNCTION public.cancel_meeting(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_meeting(UUID) TO authenticated;

COMMENT ON FUNCTION public.update_meeting_details(UUID, TEXT, TEXT, DATE, TIME, TIME, TEXT, TEXT, TEXT) IS
  'Update a scheduled/in-progress meeting through a tenant-guarded lifecycle RPC and emit meeting_updated.';
COMMENT ON FUNCTION public.cancel_meeting(UUID) IS
  'Cancel a non-completed meeting without deleting its participant or event evidence.';
