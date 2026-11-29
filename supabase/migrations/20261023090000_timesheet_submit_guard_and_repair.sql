-- Repair + authorization guard for submit_timesheet.
--
-- THE SAME DEFECT PAIR THAT WAS REPAIRED IN decide_timesheet
-- 20261008212000_timesheet_decision_guard_and_repair.sql fixed decide_timesheet
-- and recorded the lesson: an ambiguity error masked a missing authorization
-- check, so fixing only the query "would have turned a broken feature into an
-- exploitable one". submit_timesheet is the other half of the same feature and
-- was never repaired. Both defects are present again.
--
-- DEFECT 1 - the function could never succeed.
-- It is declared `RETURNS TABLE(id uuid, status text, approval_id uuid)`, and
-- PostgreSQL turns those output columns into PL/pgSQL variables named id,
-- status and approval_id. The body then read
--
--     SELECT * INTO ts FROM timesheets WHERE id = p_timesheet_id FOR UPDATE;
--
-- with an UNQUALIFIED id, which now refers to both the output variable and the
-- column. MEASURED on the fully-migrated chain:
--
--     ERROR: column reference "id" is ambiguous
--     CONTEXT: PL/pgSQL function submit_timesheet(uuid,uuid) line 6
--
-- Because the whole thing is one function invocation the error rolled back
-- everything: the totals recompute, the approvals row and the status change.
-- src/pages/TimeTracking.tsx submitWeek therefore reported "Could not submit
-- timesheet" on every attempt and weekly time approval was dead end to end.
-- The `ts RECORD` in DECLARE is a second shadowing source for the same reason.
--
-- DEFECT 2 - no authorization check, and the submitter came from the caller.
-- SECURITY DEFINER, so RLS did not apply, and the 998 blanket grant made it
-- callable by anon. `p_submitter_id` was written straight into the approvals
-- row, so any caller could submit any timesheet in any business and attribute
-- the submission to a staff member of their choosing. Verified by exploit that
-- the guard was absent: the call reached the ambiguity error, past any check.
--
-- Defect 1 masked defect 2, exactly as before: the write never landed, so the
-- missing check had no visible consequence.
--
-- AUTHORIZATION CONTRACT
--   * The submitter is the authenticated caller, resolved server-side from
--     auth.uid(). `p_submitter_id` is kept for signature compatibility and
--     accepted only when it agrees with the caller.
--   * The caller must belong to the timesheet's business.
--   * The caller may submit their OWN timesheet, or any timesheet in the
--     business when they are owner/admin/manager. That is the least privilege
--     that still serves the UI (submitWeek submits the caller's own week).
--
-- EXECUTE is revoked from anon and PUBLIC and granted to authenticated. The
-- later closure migration re-asserts the anon revoke.

CREATE OR REPLACE FUNCTION public.submit_timesheet(
  p_timesheet_id UUID,
  p_submitter_id UUID DEFAULT NULL
)
RETURNS TABLE(id UUID, status TEXT, approval_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  ts RECORD;
  v_staff RECORD;
  appr_id UUID;
BEGIN
  -- Resolve the caller. auth.uid() is NULL for a service-role/cron session;
  -- such a session is trusted server-side and skips the identity comparison,
  -- but it must still name an existing timesheet.
  SELECT s.id, s.business_id, s.role INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.active, true)
  LIMIT 1;

  IF auth.uid() IS NOT NULL THEN
    IF v_staff.id IS NULL THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
    -- A caller may only attribute a submission to themselves.
    IF p_submitter_id IS NOT NULL AND p_submitter_id IS DISTINCT FROM v_staff.id THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  -- `timesheets.id` is qualified: the output column `id` shadows the bare name.
  SELECT t.* INTO ts FROM public.timesheets t WHERE t.id = p_timesheet_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found' USING ERRCODE = 'P0002';
  END IF;

  IF v_staff.id IS NOT NULL THEN
    IF ts.business_id IS DISTINCT FROM v_staff.business_id THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
    IF ts.staff_id IS DISTINCT FROM v_staff.id
       AND v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF ts.status NOT IN ('draft', 'reopened') THEN
    RAISE EXCEPTION 'Timesheet is not in a submittable state';
  END IF;

  -- Recompute totals at submit time so the approval reflects reality.
  PERFORM public.recompute_timesheet_totals(p_timesheet_id);

  INSERT INTO public.approvals (business_id, entity_type, entity_id, requester_id,
    current_step, total_steps, status, description)
  VALUES (ts.business_id, 'timesheet', ts.id, COALESCE(v_staff.id, p_submitter_id),
    1, 1, 'pending', 'Timesheet ' || ts.week_start || ' to ' || ts.week_end)
  RETURNING approvals.id INTO appr_id;

  UPDATE public.timesheets t
  SET status = 'submitted', submitted_at = NOW(), approval_id = appr_id
  WHERE t.id = p_timesheet_id;

  -- Tag linked entries so they are locked once submitted.
  UPDATE public.time_entries e SET status = 'stopped'
  WHERE e.timesheet_id = p_timesheet_id;

  RETURN QUERY
    SELECT t.id, t.status, t.approval_id FROM public.timesheets t WHERE t.id = p_timesheet_id;
END;
$fn$;

REVOKE ALL ON FUNCTION public.submit_timesheet(UUID, UUID) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_timesheet(UUID, UUID) TO authenticated;

COMMENT ON FUNCTION public.submit_timesheet(UUID, UUID) IS
  'Submits a draft or reopened timesheet for approval. The submitter is the authenticated caller; a member may submit their own timesheet, owner/admin/manager may submit any in their business.';
