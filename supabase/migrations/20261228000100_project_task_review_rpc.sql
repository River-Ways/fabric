-- Prevent ordinary task editors from bypassing reviewer roles by writing
-- review metadata directly. Resolve the authenticated user's active staff row
-- explicitly; do not rely on has_business_role(), whose server-session
-- semantics intentionally allow trusted non-user contexts.
CREATE OR REPLACE FUNCTION public.guard_project_task_review_fields()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.review_status IS DISTINCT FROM OLD.review_status
     OR NEW.review_comment IS DISTINCT FROM OLD.review_comment
     OR NEW.reviewed_by IS DISTINCT FROM OLD.reviewed_by
     OR NEW.reviewed_at IS DISTINCT FROM OLD.reviewed_at THEN
    IF auth.uid() IS NOT NULL AND NOT EXISTS (
      SELECT 1
        FROM public.get_current_staff() AS s
       WHERE s.business_id = OLD.business_id
         AND s.role = ANY(ARRAY['owner', 'admin', 'manager', 'team_lead']::TEXT[])
    ) THEN
      RAISE EXCEPTION 'Only active business owners, admins, managers or team leads may change task review fields'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_project_task_review_fields() FROM PUBLIC;

DROP TRIGGER IF EXISTS trg_guard_project_task_review_fields ON public.tasks;
CREATE TRIGGER trg_guard_project_task_review_fields
BEFORE UPDATE OF review_status, review_comment, reviewed_by, reviewed_at
ON public.tasks
FOR EACH ROW
EXECUTE FUNCTION public.guard_project_task_review_fields();

-- Authorize task review decisions on the server, not only in the Projects UI.
-- Uses the review columns introduced by 084_task_management_enhancements.sql.
CREATE OR REPLACE FUNCTION public.review_project_task(
  p_task_id UUID,
  p_decision TEXT,
  p_comment TEXT DEFAULT NULL
)
RETURNS TABLE (
  id UUID,
  status TEXT,
  review_status TEXT,
  review_comment TEXT,
  reviewed_by UUID,
  reviewed_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_staff_id UUID;
  v_reviewed_at TIMESTAMPTZ := clock_timestamp();
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_decision IS NULL OR p_decision NOT IN ('satisfactory', 'needs_rework') THEN
    RAISE EXCEPTION 'Unsupported task review decision' USING ERRCODE = '22023';
  END IF;

  IF p_decision = 'needs_rework' AND NULLIF(BTRIM(COALESCE(p_comment, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Feedback is required when returning a task for rework' USING ERRCODE = '22023';
  END IF;

  -- Lock the completed task while authorizing and reviewing it. The role check
  -- is based on the authenticated user's active staff identity in this exact
  -- business; no service-session shortcut is accepted for this user RPC.
  SELECT t.business_id
    INTO v_business_id
    FROM public.tasks AS t
   WHERE t.id = p_task_id
     AND t.project_id IS NOT NULL
     AND t.status = 'done'
   FOR UPDATE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Completed project task not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT s.id
    INTO v_staff_id
    FROM public.get_current_staff() AS s
   WHERE s.business_id = v_business_id
     AND s.role = ANY(ARRAY['owner', 'admin', 'manager', 'team_lead']::TEXT[])
   LIMIT 1;

  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Active owner, admin, manager or team lead membership required' USING ERRCODE = '42501';
  END IF;

  UPDATE public.tasks AS t
     SET status = CASE WHEN p_decision = 'needs_rework' THEN 'in_progress' ELSE t.status END,
         review_status = p_decision,
         review_comment = NULLIF(BTRIM(COALESCE(p_comment, '')), ''),
         reviewed_by = v_staff_id,
         reviewed_at = v_reviewed_at
   WHERE t.id = p_task_id
     AND t.business_id = v_business_id
     AND t.project_id IS NOT NULL
     AND t.status = 'done';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Task changed before review could be saved' USING ERRCODE = '40001';
  END IF;

  IF p_decision = 'needs_rework' THEN
    UPDATE public.work_dependencies
       SET satisfied = FALSE
     WHERE business_id = v_business_id
       AND dependent_type = 'task'
       AND prerequisite_type = 'task'
       AND prerequisite_id = p_task_id;
  END IF;

  RETURN QUERY
  SELECT t.id, t.status, t.review_status, t.review_comment, t.reviewed_by, t.reviewed_at
    FROM public.tasks AS t
   WHERE t.id = p_task_id
     AND t.business_id = v_business_id;
END;
$$;

REVOKE ALL ON FUNCTION public.review_project_task(UUID, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.review_project_task(UUID, TEXT, TEXT) TO authenticated;
