-- Repair + tenant guard for decide_timesheet.
--
-- TWO DEFECTS
--
-- 1. The function could never succeed. Its final statement was
--
--      RETURN QUERY SELECT timesheets.id, timesheets.status
--                   FROM timesheets WHERE id = p_timesheet_id;
--
--    The DECLARE block shadows the table name with `ts RECORD`, but the WHERE
--    clause is unqualified and both the table and the record expose `id`, so
--    every call raised `column reference "id" is ambiguous`. Because the whole
--    statement is one function invocation, the error rolled back the status
--    updates above it -- the timesheet was never approved or rejected. The
--    UI (src/pages/TimeTracking.tsx decideTimesheet) therefore reported
--    "Could not update timesheet" on every attempt, and manager timesheet
--    approval was dead.
--
-- 2. It had no authorization check and took the approver's identity from the
--    caller (`p_approver_id`). It is SECURITY DEFINER, so RLS did not apply,
--    and the 998 blanket grant made it callable by anon. Anyone could have
--    approved any timesheet in any business and attributed the approval to a
--    staff member of their choosing.
--
--    Defect 1 masked defect 2: the ambiguity error meant the write never
--    landed, so the missing check had no visible consequence. Fixing only the
--    query would have turned a broken feature into an exploitable one. Both
--    are fixed together.
--
-- Authorization contract: the approver is the authenticated caller, resolved
-- server-side; p_approver_id is accepted for signature compatibility but
-- ignored when it disagrees with the caller. Approving requires
-- owner/admin/manager in the timesheet's business.

CREATE OR REPLACE FUNCTION public.decide_timesheet(
  p_timesheet_id UUID,
  p_decision TEXT,
  p_approver_id UUID DEFAULT NULL,
  p_reason TEXT DEFAULT NULL
)
RETURNS TABLE(id UUID, status TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  ts RECORD;
  v_staff RECORD;
BEGIN
  IF p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Decision must be approved or rejected';
  END IF;

  SELECT s.id, s.business_id, s.role INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  -- A caller may only attribute a decision to themselves. Ignoring the
  -- parameter outright keeps the existing client signature working without
  -- trusting it.
  IF p_approver_id IS NOT NULL AND p_approver_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO ts FROM public.timesheets WHERE timesheets.id = p_timesheet_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found' USING ERRCODE = 'P0002';
  END IF;

  IF ts.business_id IS DISTINCT FROM v_staff.business_id
     OR v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF ts.status <> 'submitted' THEN
    RAISE EXCEPTION 'Only submitted timesheets can be decided';
  END IF;

  UPDATE public.timesheets SET
    status = p_decision,
    approved_by = v_staff.id,
    approved_at = CASE WHEN p_decision = 'approved' THEN NOW() ELSE approved_at END,
    rejection_reason = p_reason
  WHERE timesheets.id = p_timesheet_id;

  IF ts.approval_id IS NOT NULL THEN
    UPDATE public.approvals SET status = p_decision, updated_at = NOW()
    WHERE approvals.id = ts.approval_id;
  END IF;

  -- Rejection reopens the week for editing.
  IF p_decision = 'rejected' THEN
    UPDATE public.timesheets SET status = 'reopened' WHERE timesheets.id = p_timesheet_id;
  END IF;

  RETURN QUERY
    SELECT t.id, t.status FROM public.timesheets t WHERE t.id = p_timesheet_id;
END;
$fn$;

REVOKE ALL ON FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) TO authenticated;

COMMENT ON FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) IS
  'Approves or rejects a submitted timesheet. Requires owner/admin/manager in the timesheet''s business; the approver is the authenticated caller.';
