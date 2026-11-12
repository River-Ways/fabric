-- Meeting, decision and ticket RPCs resolve the target record first and require
-- strictly active membership in that record's business. The report generator
-- retains its trusted service_role edge-processing path.
CREATE OR REPLACE FUNCTION public.generate_meeting_report(
  p_meeting_id UUID,
  p_send_notifications BOOLEAN DEFAULT true
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, auth, storage, pg_temp
AS $$
DECLARE
  v_actor_staff_id UUID;
  v_business_id UUID;
  v_meeting RECORD;
  v_summary TEXT;
  v_key_points TEXT[];
  v_decisions JSONB;
  v_actions JSONB;
  v_attendees JSONB;
  v_report_data JSONB;
  v_report_id UUID;
  v_attendee RECORD;
  v_notify_count INT := 0;
BEGIN
  SELECT * INTO v_meeting FROM public.meetings WHERE id = p_meeting_id FOR UPDATE;
  IF v_meeting.business_id IS NULL THEN RETURN jsonb_build_object('error', 'Not authorized'); END IF;
  v_business_id := v_meeting.business_id;
  IF auth.role() = 'service_role' THEN
    v_actor_staff_id := NULL;
  ELSE
    SELECT s.id INTO v_actor_staff_id FROM public.staff s
    WHERE s.user_id=auth.uid() AND s.business_id=v_business_id
      AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
    IF v_actor_staff_id IS NULL THEN RETURN jsonb_build_object('error', 'Not authorized'); END IF;
  END IF;

  SELECT summary INTO v_summary FROM public.meeting_summaries
  WHERE meeting_id = p_meeting_id ORDER BY created_at DESC LIMIT 1;

  SELECT key_points INTO v_key_points FROM public.meeting_summaries
  WHERE meeting_id = p_meeting_id ORDER BY created_at DESC LIMIT 1;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', d.id, 'text', d.decision_text, 'rationale', d.rationale,
    'status', d.status, 'timestamp_ms', d.timestamp_ms
  )), '[]'::jsonb) INTO v_decisions
  FROM public.meeting_decisions d WHERE d.meeting_id = p_meeting_id;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', a.id, 'text', a.action_text, 'assignee_id', a.assignee_id,
    'due_date', a.due_date, 'priority', a.priority, 'status', a.status,
    'task_id', a.task_id
  )), '[]'::jsonb) INTO v_actions
  FROM public.meeting_actions a WHERE a.meeting_id = p_meeting_id;

  v_attendees := COALESCE(v_meeting.attendees, '[]'::jsonb);

  v_report_data := jsonb_build_object(
    'meeting', jsonb_build_object(
      'id', v_meeting.id, 'title', v_meeting.title,
      'date', v_meeting.date, 'start_time', v_meeting.start_time,
      'end_time', v_meeting.end_time, 'location', v_meeting.location,
      'meeting_link', v_meeting.meeting_link
    ),
    'summary', COALESCE(v_summary, ''),
    'key_points', COALESCE(v_key_points, '[]'::jsonb),
    'decisions', v_decisions,
    'actions', v_actions,
    'attendees', v_attendees,
    'generated_at', NOW(),
    'generated_by', v_actor_staff_id
  );

  INSERT INTO public.meeting_reports (meeting_id, business_id, generated_by, report_data)
  VALUES (p_meeting_id, v_business_id, v_actor_staff_id, v_report_data)
  RETURNING id INTO v_report_id;

  IF p_send_notifications THEN
    FOR v_attendee IN
      SELECT s.id, s.user_id FROM public.staff s
      WHERE s.business_id = v_business_id
        AND s.is_active IS TRUE AND s.active IS TRUE
        AND (
          s.id = v_meeting.staff_id
          OR s.id = ANY (SELECT * FROM jsonb_array_elements_text(v_attendees))
        )
    LOOP
      BEGIN
        INSERT INTO public.notifications (user_id, business_id, title, message, category, channel, entity_type, entity_id, data)
        VALUES (
          v_attendee.user_id,
          v_business_id,
          'Meeting report ready: ' || v_meeting.title,
          'The post-meeting report for "' || v_meeting.title || '" is ready to review.',
          'meeting',
          'both',
          'meeting',
          p_meeting_id,
          jsonb_build_object('report_id', v_report_id, 'meeting_id', p_meeting_id)
        );
        v_notify_count := v_notify_count + 1;
      EXCEPTION WHEN OTHERS THEN NULL;
      END;
    END LOOP;

    UPDATE public.meeting_reports
    SET sent_to = ARRAY(
      SELECT s.id FROM public.staff s
      WHERE s.business_id = v_business_id AND s.is_active IS TRUE AND s.active IS TRUE
        AND (s.id = v_meeting.staff_id OR s.id = ANY (SELECT * FROM jsonb_array_elements_text(v_attendees)))
    ),
    sent_at = NOW()
    WHERE id = v_report_id;
  END IF;

  BEGIN
    PERFORM public.emit_business_event(
      p_business_id := v_business_id,
      p_event_type := 'meeting_report_generated',
      p_entity_type := 'meeting',
      p_entity_id := p_meeting_id,
      p_payload := jsonb_build_object('meeting_id', p_meeting_id, 'report_id', v_report_id, 'notified', v_notify_count),
      p_actor_id := v_actor_staff_id,
      p_source := 'system'
    );
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  RETURN jsonb_build_object(
    'report_id', v_report_id,
    'report_data', v_report_data,
    'notified', v_notify_count
  );
END;
$$

CREATE OR REPLACE FUNCTION public.get_meeting_reports(p_meeting_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v_business_id uuid; v_actor public.staff%ROWTYPE; v_reports jsonb;
BEGIN
 SELECT m.business_id INTO v_business_id FROM public.meetings m WHERE m.id=p_meeting_id;
 IF v_business_id IS NULL THEN RETURN '[]'::jsonb; END IF;
 SELECT * INTO v_actor FROM public.staff s WHERE s.user_id=auth.uid()
   AND s.business_id=v_business_id AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
 IF v_actor.id IS NULL THEN RETURN '[]'::jsonb; END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object('id',r.id,'meeting_id',r.meeting_id,
   'report_data',r.report_data,'sent_to',r.sent_to,'sent_at',r.sent_at,'created_at',r.created_at)
   ORDER BY r.created_at DESC),'[]'::jsonb)
 INTO v_reports FROM public.meeting_reports r
 WHERE r.meeting_id=p_meeting_id AND r.business_id=v_business_id;
 RETURN v_reports;
END;
$$;

CREATE OR REPLACE FUNCTION public.record_decision_learning(
 p_decision_id uuid,p_actual_outcome text,p_what_worked text,p_what_learned text,p_tags text[] DEFAULT '{}'
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v_decision public.decisions%ROWTYPE; v_actor public.staff%ROWTYPE;
BEGIN
 SELECT * INTO v_decision FROM public.decisions d WHERE d.id=p_decision_id FOR UPDATE;
 IF v_decision.id IS NULL THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_actor FROM public.staff s WHERE s.user_id=auth.uid()
   AND s.business_id=v_decision.business_id AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
 IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF;
 UPDATE public.decisions SET actual_outcome=p_actual_outcome,what_worked=p_what_worked,
   what_learned=p_what_learned,learning_tags=p_tags,status='reviewed',updated_at=now()
 WHERE id=p_decision_id AND business_id=v_decision.business_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_ticket_with_replies(p_ticket_id uuid)
RETURNS TABLE(ticket_id uuid,subject text,description text,status text,priority text,category text,
 customer_name text,customer_email text,assignee_id uuid,assignee_name text,created_at timestamptz,
 reply_id uuid,reply_sender_type text,reply_sender_name text,reply_content text,
 reply_is_internal boolean,reply_created_at timestamptz)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE v_business_id uuid; v_actor public.staff%ROWTYPE;
BEGIN
 SELECT t.business_id INTO v_business_id FROM public.tickets t WHERE t.id=p_ticket_id;
 IF v_business_id IS NULL THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_actor FROM public.staff s WHERE s.user_id=auth.uid()
   AND s.business_id=v_business_id AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
 IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT t.id,t.subject,t.description,t.status,t.priority,t.category,t.customer_name,
   t.customer_email,t.assignee_id,COALESCE(a.full_name,a.name),t.created_at,r.id,r.sender_type,
   r.sender_name,r.content,r.is_internal,r.created_at
 FROM public.tickets t LEFT JOIN public.staff a ON a.id=t.assignee_id
 LEFT JOIN public.ticket_replies r ON r.ticket_id=t.id
 WHERE t.id=p_ticket_id AND t.business_id=v_business_id
 ORDER BY r.created_at ASC NULLS FIRST;
END;
$$;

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
    SELECT s.id INTO v_staff_id FROM public.staff s
    WHERE s.user_id=auth.uid() AND s.business_id=v_business_id
      AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;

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
$function$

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

  SELECT * INTO v_staff FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business_id
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;

  IF v_staff.id IS NULL THEN RETURN false; END IF;

  IF v_part.user_id IS DISTINCT FROM auth.uid()
     AND (v_staff.role IS NULL OR v_staff.role NOT IN ('owner','admin','manager')) THEN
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
$function$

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

  SELECT * INTO v_staff FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=v_business_id
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;

  IF v_staff.id IS NULL THEN RETURN false; END IF;

  IF v_participant.user_id IS DISTINCT FROM auth.uid()
     AND (v_staff.role IS NULL OR v_staff.role NOT IN ('owner','admin','manager')) THEN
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
$function$

REVOKE ALL ON FUNCTION public.generate_meeting_report(uuid,boolean) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.get_meeting_reports(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.record_decision_learning(uuid,text,text,text,text[]) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.get_ticket_with_replies(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.join_meeting(uuid,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.leave_meeting(uuid,uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.record_meeting_participant_event(uuid,uuid,text,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.generate_meeting_report(uuid,boolean) TO authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_meeting_reports(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_decision_learning(uuid,text,text,text,text[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_ticket_with_replies(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.join_meeting(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.leave_meeting(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_meeting_participant_event(uuid,uuid,text,jsonb) TO authenticated;
