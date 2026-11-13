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
  v_id UUID;
  v_priority TEXT := COALESCE(p_priority, 'medium');
BEGIN
  SELECT * INTO v_staff FROM public.get_current_staff() LIMIT 1;
  IF v_staff.id IS NULL OR v_staff.business_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  IF NULLIF(BTRIM(p_action_text), '') IS NULL THEN
    RAISE EXCEPTION 'Action text is required' USING ERRCODE = '22023';
  END IF;

  IF v_priority NOT IN ('low', 'medium', 'high', 'urgent') THEN
    RAISE EXCEPTION 'Invalid action priority' USING ERRCODE = '22023';
  END IF;

  SELECT m.business_id
    INTO v_business_id
    FROM public.meetings m
   WHERE m.id = p_meeting_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = 'P0002';
  END IF;

  IF v_staff.business_id IS DISTINCT FROM v_business_id THEN
    RAISE EXCEPTION 'Not authorized for this meeting' USING ERRCODE = '42501';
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
  v_task_id UUID;
  v_assignee_id UUID;
  v_due_date DATE;
  v_priority TEXT;
  v_title TEXT;
BEGIN
  SELECT * INTO v_staff FROM public.get_current_staff() LIMIT 1;
  IF v_staff.id IS NULL OR v_staff.business_id IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  -- Serialize promotion attempts for the same action. A second request sees
  -- the first task_id after the lock is released and returns it, not a duplicate.
  SELECT *
    INTO v_action
    FROM public.meeting_actions
   WHERE id = p_action_id
     AND business_id = v_staff.business_id
   FOR UPDATE;

  IF v_action.id IS NULL THEN
    RAISE EXCEPTION 'Meeting action not found or not authorized' USING ERRCODE = '42501';
  END IF;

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
