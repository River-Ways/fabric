-- Keep the legacy timesheet RPC signature for compatibility, but route every
-- decision through the canonical approval engine so authority, self-approval,
-- repeated-actor, separation-of-duties and audit controls cannot be bypassed.
-- The workspace-scope migration on the redesign base introduced a five-argument
-- SECURITY DEFINER overload that directly updated timesheets and approvals,
-- bypassing configured approvers, separation of duties and approval_actions.
-- Retire it; every decision must use the canonical four-argument RPC below.
DROP FUNCTION IF EXISTS public.decide_timesheet(UUID, TEXT, UUID, TEXT, UUID);

CREATE OR REPLACE FUNCTION public.decide_timesheet(
  p_timesheet_id UUID,
  p_decision TEXT,
  p_approver_id UUID DEFAULT NULL,
  p_reason TEXT DEFAULT NULL
)
RETURNS TABLE(id UUID, status TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_timesheet public.timesheets%ROWTYPE;
  v_actor public.staff%ROWTYPE;
BEGIN
  IF p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Decision must be approved or rejected';
  END IF;

  SELECT * INTO v_timesheet
  FROM public.timesheets
  WHERE timesheets.id = p_timesheet_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff
  WHERE user_id = auth.uid()
    AND business_id = v_timesheet.business_id
    AND COALESCE(active, TRUE) = TRUE
    AND COALESCE(is_active, TRUE) = TRUE
  LIMIT 1;

  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF p_approver_id IS NOT NULL AND p_approver_id IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_timesheet.status IS DISTINCT FROM 'submitted' THEN
    RAISE EXCEPTION 'Only submitted timesheets can be decided';
  END IF;

  IF v_timesheet.approval_id IS NULL THEN
    RAISE EXCEPTION 'Timesheet has no linked approval request; submit it again through the timesheet workflow';
  END IF;

  PERFORM public.decide_approval_request(
    v_timesheet.approval_id,
    CASE WHEN p_decision = 'approved' THEN 'approve' ELSE 'reject' END,
    p_reason
  );

  RETURN QUERY
  SELECT current_timesheet.id, current_timesheet.status
  FROM public.timesheets current_timesheet
  WHERE current_timesheet.id = p_timesheet_id;
END;
$$;

REVOKE ALL ON FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) TO authenticated;
