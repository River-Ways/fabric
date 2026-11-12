-- Resolve the actor in the meeting action's tenant, never by arbitrary membership row order.
-- A user may hold memberships in multiple subsidiaries; get_current_staff()
-- can therefore return more than one row for the same auth.uid().
CREATE OR REPLACE FUNCTION public.create_action_task(
  p_action_id uuid,
  p_title text,
  p_assignee_id uuid DEFAULT NULL::uuid,
  p_due_date date DEFAULT NULL::date,
  p_priority text DEFAULT 'medium'::text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE
  v_staff RECORD;
  v_action RECORD;
  v_task_id uuid;
BEGIN
  -- Resolve the target resource first; it establishes the tenant context.
  SELECT * INTO v_action
  FROM public.meeting_actions
  WHERE id = p_action_id;

  IF v_action.id IS NULL THEN
    RETURN NULL;
  END IF;

  -- The actor must have an active membership in that exact business.
  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_action.business_id
    AND COALESCE(s.is_active, s.active, true) = true
    AND COALESCE(s.active, s.is_active, true) = true
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RETURN NULL;
  END IF;

  IF p_assignee_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.id = p_assignee_id
      AND s.business_id = v_action.business_id
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
  ) THEN
    RETURN NULL;
  END IF;

  INSERT INTO public.tasks(
    business_id, title, assignee_id, due_date, priority, status, created_by
  )
  VALUES (
    v_action.business_id, p_title, p_assignee_id, p_due_date,
    p_priority, 'todo', v_staff.id
  )
  RETURNING id INTO v_task_id;

  UPDATE public.meeting_actions
  SET task_id = v_task_id, status = 'in_progress'
  WHERE id = p_action_id
    AND business_id = v_action.business_id;

  BEGIN
    PERFORM public.emit_business_event(
      v_action.business_id,
      'meeting_action_to_task',
      v_task_id,
      jsonb_build_object('action_id', p_action_id, 'meeting_id', v_action.meeting_id)
    );
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RETURN v_task_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_action_task(uuid,text,uuid,date,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_action_task(uuid,text,uuid,date,text) TO authenticated;
