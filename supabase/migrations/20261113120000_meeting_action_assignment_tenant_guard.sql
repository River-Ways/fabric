-- Enforce meeting visibility in SECURITY DEFINER write paths. Tenant membership
-- is not sufficient to contribute to a private or participant-only meeting.
CREATE OR REPLACE FUNCTION public.assert_meeting_actor_access(
  p_meeting_id UUID,
  p_staff_id UUID
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_visibility TEXT;
  v_host_id UUID;
BEGIN
  SELECT COALESCE(m.visibility, 'business'), m.created_by
    INTO v_visibility, v_host_id
    FROM public.meetings m
   WHERE m.id = p_meeting_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Meeting not found or not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_visibility NOT IN ('business', 'participants', 'private') THEN
    RAISE EXCEPTION 'Meeting visibility is invalid' USING ERRCODE = '42501';
  END IF;

  IF v_visibility = 'private' AND v_host_id IS DISTINCT FROM p_staff_id THEN
    RAISE EXCEPTION 'Private meeting access is restricted to its host' USING ERRCODE = '42501';
  END IF;

  IF v_visibility = 'participants'
     AND v_host_id IS DISTINCT FROM p_staff_id
     AND NOT EXISTS (
       SELECT 1
         FROM public.meeting_participants mp
        WHERE mp.meeting_id = p_meeting_id
          AND mp.staff_id = p_staff_id
          AND mp.role IN ('host', 'co_host', 'participant')
          AND mp.status IN ('invited', 'joined', 'left')
     ) THEN
    RAISE EXCEPTION 'Meeting participant access is required' USING ERRCODE = '42501';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.assert_meeting_actor_access(UUID, UUID) FROM PUBLIC, anon, authenticated;

-- Meeting creation must attribute the actor to the exact active membership
-- in the requested business. Never accept a caller-selected created_by row.
CREATE OR REPLACE FUNCTION public.create_meeting(
  p_business_id UUID,
  p_title TEXT,
  p_scheduled_start TIMESTAMPTZ DEFAULT NULL,
  p_scheduled_end TIMESTAMPTZ DEFAULT NULL,
  p_meeting_type TEXT DEFAULT 'internal',
  p_visibility TEXT DEFAULT 'business',
  p_description TEXT DEFAULT NULL,
  p_created_by UUID DEFAULT NULL
) RETURNS TABLE(meeting_id UUID, join_token TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_staff_id UUID;
  v_actor_count INTEGER;
  v_meeting_id UUID;
  v_token TEXT;
BEGIN
  IF p_business_id IS NULL OR NULLIF(BTRIM(p_title), '') IS NULL THEN
    RAISE EXCEPTION 'business_id and title are required' USING ERRCODE = '22023';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized to create meetings for this business' USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF p_created_by IS NOT NULL AND p_created_by IS DISTINCT FROM v_staff_id THEN
    RAISE EXCEPTION 'Meeting creator must be the authenticated active business member' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.meetings (
    business_id, staff_id, created_by, title, description,
    meeting_type, scheduled_start, scheduled_end, visibility, status,
    date, start_time, end_time
  ) VALUES (
    p_business_id, v_staff_id, v_staff_id, BTRIM(p_title), p_description,
    COALESCE(p_meeting_type, 'internal'), p_scheduled_start, p_scheduled_end,
    COALESCE(p_visibility, 'business'), 'scheduled',
    COALESCE(p_scheduled_start, NOW())::DATE,
    COALESCE(p_scheduled_start, NOW())::TIME,
    COALESCE(p_scheduled_end, COALESCE(p_scheduled_start, NOW()) + INTERVAL '1 hour')::TIME
  ) RETURNING id INTO v_meeting_id;

  v_token := encode(gen_random_bytes(24), 'hex');
  INSERT INTO public.meeting_participants (meeting_id, staff_id, user_id, role, status)
  VALUES (v_meeting_id, v_staff_id, auth.uid(), 'host', 'invited');

  PERFORM public.emit_business_event(
    p_business_id := p_business_id,
    p_event_type := 'meeting_created',
    p_entity_type := 'meeting',
    p_entity_id := v_meeting_id,
    p_payload := jsonb_build_object('meeting_id', v_meeting_id, 'title', p_title, 'meeting_type', p_meeting_type),
    p_actor_id := v_staff_id,
    p_source := 'system'
  );

  RETURN QUERY SELECT v_meeting_id, v_token;
END;
$$;

REVOKE ALL ON FUNCTION public.create_meeting(UUID, TEXT, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_meeting(UUID, TEXT, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, TEXT, UUID) TO authenticated;

-- Governance overload used by the current Meetings client.
CREATE OR REPLACE FUNCTION public.create_meeting(
  p_business_id UUID,
  p_title TEXT,
  p_scheduled_start TIMESTAMPTZ DEFAULT NULL,
  p_scheduled_end TIMESTAMPTZ DEFAULT NULL,
  p_meeting_type TEXT DEFAULT 'internal',
  p_visibility TEXT DEFAULT 'business',
  p_description TEXT DEFAULT NULL,
  p_created_by UUID DEFAULT NULL,
  p_board_committee_id UUID DEFAULT NULL
) RETURNS TABLE(meeting_id UUID, join_token TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_staff_id UUID;
  v_actor_count INTEGER;
  v_meeting_id UUID;
  v_token TEXT;
BEGIN
  IF p_business_id IS NULL OR NULLIF(BTRIM(p_title), '') IS NULL THEN
    RAISE EXCEPTION 'business_id and title are required' USING ERRCODE = '22023';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized to create meetings for this business' USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF p_created_by IS NOT NULL AND p_created_by IS DISTINCT FROM v_staff_id THEN
    RAISE EXCEPTION 'Meeting creator must be the authenticated active business member' USING ERRCODE = '42501';
  END IF;

  IF p_board_committee_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.board_committees bc
    WHERE bc.id = p_board_committee_id
      AND bc.business_id = p_business_id
      AND bc.is_active
  ) THEN
    RAISE EXCEPTION 'Committee not found in this business' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.meetings (
    business_id, staff_id, created_by, title, description,
    meeting_type, scheduled_start, scheduled_end, visibility, status,
    board_committee_id, date
  ) VALUES (
    p_business_id, v_staff_id, v_staff_id, BTRIM(p_title), p_description,
    COALESCE(p_meeting_type, 'internal'), p_scheduled_start,
    p_scheduled_end, COALESCE(p_visibility, 'business'), 'scheduled',
    p_board_committee_id, COALESCE(p_scheduled_start::DATE, CURRENT_DATE)
  ) RETURNING id INTO v_meeting_id;

  v_token := encode(gen_random_bytes(24), 'hex');
  INSERT INTO public.meeting_participants (meeting_id, staff_id, user_id, role, status)
  VALUES (v_meeting_id, v_staff_id, auth.uid(), 'host', 'invited');

  PERFORM public.emit_business_event(
    p_business_id := p_business_id,
    p_event_type := 'meeting_created',
    p_entity_type := 'meeting',
    p_entity_id := v_meeting_id,
    p_payload := jsonb_build_object(
      'meeting_id', v_meeting_id, 'title', p_title,
      'board_committee_id', p_board_committee_id, 'governance', true
    ),
    p_actor_id := v_staff_id
  );

  RETURN QUERY SELECT v_meeting_id, v_token;
END;
$$;

REVOKE ALL ON FUNCTION public.create_meeting(UUID, TEXT, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, TEXT, UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_meeting(UUID, TEXT, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, TEXT, UUID, UUID) TO authenticated;

-- Record decisions using the exact active staff membership for the
-- business that owns the meeting; never attribute to an arbitrary membership.
CREATE OR REPLACE FUNCTION public.save_meeting_decision(
  p_meeting_id UUID,
  p_decision_text TEXT,
  p_rationale TEXT DEFAULT NULL,
  p_status TEXT DEFAULT 'decided'
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_staff RECORD;
  v_business_id UUID;
  v_actor_count INTEGER;
  v_id UUID;
BEGIN
  SELECT m.business_id INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized for this meeting' USING ERRCODE = '42501';
  END IF;

  SELECT s.* INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  PERFORM public.assert_meeting_actor_access(p_meeting_id, v_staff.id);

  IF NULLIF(BTRIM(p_decision_text), '') IS NULL THEN
    RAISE EXCEPTION 'Decision text is required' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.meeting_decisions (
    business_id, meeting_id, decision_text, rationale, decided_by, status
  )
  VALUES (
    v_business_id, p_meeting_id, BTRIM(p_decision_text),
    p_rationale, v_staff.id, p_status
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.save_meeting_decision(UUID, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_meeting_decision(UUID, TEXT, TEXT, TEXT) TO authenticated;

-- Meeting action assignment must be tenant-safe and task promotion must be
-- idempotent. The UI now captures an owner, due date and priority; this
-- migration makes those fields safe at the database boundary as well.
--
-- No production database is modified by this file. It is part of the feature
-- branch migration chain and must pass the normal fresh-replay and security
-- suites before release.

CREATE OR REPLACE FUNCTION public.save_meeting_action(
  p_meeting_id UUID,
  p_action_text TEXT,
  p_assignee_id UUID DEFAULT NULL,
  p_due_date DATE DEFAULT NULL,
  p_priority TEXT DEFAULT 'medium'
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_staff RECORD;
  v_business_id UUID;
  v_actor_count INTEGER;
  v_id UUID;
  v_priority TEXT := COALESCE(p_priority, 'medium');
BEGIN
  -- Resolve the actor in the meeting's business. get_current_staff() can
  -- return an arbitrary home-business row for multi-business identities.
  SELECT m.business_id INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized for this meeting' USING ERRCODE = '42501';
  END IF;

  SELECT s.* INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  PERFORM public.assert_meeting_actor_access(p_meeting_id, v_staff.id);

  IF NULLIF(BTRIM(p_action_text), '') IS NULL THEN
    RAISE EXCEPTION 'Action text is required' USING ERRCODE = '22023';
  END IF;

  IF v_priority NOT IN ('low', 'medium', 'high', 'urgent') THEN
    RAISE EXCEPTION 'Invalid action priority' USING ERRCODE = '22023';
  END IF;

  IF p_assignee_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
      FROM public.staff s
     WHERE s.id = p_assignee_id
       AND s.business_id = v_business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
  ) THEN
    RAISE EXCEPTION 'Action owner must belong to the same business' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.meeting_actions (
    business_id, meeting_id, action_text, assignee_id, due_date, priority, status
  )
  VALUES (
    v_business_id, p_meeting_id, BTRIM(p_action_text),
    p_assignee_id, p_due_date, v_priority, 'open'
  )
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.save_meeting_action(UUID, TEXT, UUID, DATE, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.save_meeting_action(UUID, TEXT, UUID, DATE, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_action_task(
  p_action_id UUID,
  p_title TEXT,
  p_assignee_id UUID DEFAULT NULL,
  p_due_date DATE DEFAULT NULL,
  p_priority TEXT DEFAULT 'medium'
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_staff RECORD;
  v_action RECORD;
  v_business_id UUID;
  v_actor_count INTEGER;
  v_task_id UUID;
  v_assignee_id UUID;
  v_due_date DATE;
  v_priority TEXT;
  v_title TEXT;
BEGIN
  -- Derive the target business from the action before resolving the actor.
  SELECT ma.business_id INTO v_business_id
  FROM public.meeting_actions ma
  WHERE ma.id = p_action_id;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting action not found or not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Meeting action not found or not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT s.* INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  -- Serialize promotion attempts for the same action. A second request sees
  -- the first task_id after the lock is released and returns it, not a duplicate.
  SELECT *
    INTO v_action
    FROM public.meeting_actions
   WHERE id = p_action_id
     AND business_id = v_business_id
   FOR UPDATE;

  IF v_action.id IS NULL THEN
    RAISE EXCEPTION 'Meeting action not found or not authorized' USING ERRCODE = '42501';
  END IF;

  PERFORM public.assert_meeting_actor_access(v_action.meeting_id, v_staff.id);

  IF v_action.task_id IS NOT NULL THEN
    RETURN v_action.task_id;
  END IF;

  v_assignee_id := COALESCE(p_assignee_id, v_action.assignee_id);
  v_due_date := COALESCE(p_due_date, v_action.due_date);
  v_priority := COALESCE(NULLIF(p_priority, ''), v_action.priority, 'medium');
  v_title := COALESCE(NULLIF(BTRIM(p_title), ''), v_action.action_text);

  IF v_priority NOT IN ('low', 'medium', 'high', 'urgent') THEN
    RAISE EXCEPTION 'Invalid task priority' USING ERRCODE = '22023';
  END IF;

  IF v_assignee_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
      FROM public.staff s
     WHERE s.id = v_assignee_id
       AND s.business_id = v_staff.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
  ) THEN
    RAISE EXCEPTION 'Task owner must belong to the same business' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.tasks (
    business_id, title, assignee_id, due_date, priority, status, created_by
  )
  VALUES (
    v_action.business_id, v_title, v_assignee_id, v_due_date,
    v_priority, 'todo', v_staff.id
  )
  RETURNING id INTO v_task_id;

  UPDATE public.meeting_actions
     SET task_id = v_task_id,
         assignee_id = v_assignee_id,
         due_date = v_due_date,
         priority = v_priority,
         status = 'in_progress',
         updated_at = NOW()
   WHERE id = p_action_id;

  BEGIN
    PERFORM public.emit_business_event(
      p_business_id := v_staff.business_id,
      p_event_type := 'meeting_action_to_task',
      p_entity_type := 'task',
      p_entity_id := v_task_id,
      p_payload := jsonb_build_object(
        'action_id', p_action_id,
        'meeting_id', v_action.meeting_id
      ),
      p_actor_id := v_staff.id,
      p_source := 'system'
    );
  EXCEPTION WHEN OTHERS THEN
    -- Telemetry must not roll back the task and its meeting link.
    NULL;
  END;

  RETURN v_task_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_action_task(UUID, TEXT, UUID, DATE, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_action_task(UUID, TEXT, UUID, DATE, TEXT) TO authenticated;
