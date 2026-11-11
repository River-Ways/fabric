-- Active-workspace authorization for time tracking, leave and timesheets.
-- The legacy RPCs below resolved staff by auth.uid() alone. That is ambiguous
-- for users with more than one business membership and unsafe for approvals.

CREATE OR REPLACE FUNCTION public.require_active_staff_in_business(p_business_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_staff_id uuid;
BEGIN
  IF p_business_id IS NULL OR auth.uid() IS NULL THEN
    RAISE EXCEPTION 'An authenticated workspace employee is required.'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.id
    INTO v_staff_id
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = p_business_id
     AND COALESCE(s.is_active, true) = true
   ORDER BY s.id
   LIMIT 1;

  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'You do not have an active employee profile in this workspace.'
      USING ERRCODE = '42501';
  END IF;

  RETURN v_staff_id;
END;
$$;

REVOKE ALL ON FUNCTION public.require_active_staff_in_business(uuid) FROM PUBLIC, anon, authenticated;

-- Keep every time entry's employee, business, task, project and timesheet
-- references inside one tenant, including direct table writes.
CREATE OR REPLACE FUNCTION public.assert_time_entry_tenant()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.id = NEW.staff_id
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true) = true
  ) THEN
    RAISE EXCEPTION 'Time entry employee and business must match.'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.task_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.tasks t
     WHERE t.id = NEW.task_id
       AND t.business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Time entry task must belong to the same business.'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.project_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.projects p
     WHERE p.id = NEW.project_id
       AND p.business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Time entry project must belong to the same business.'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.timesheet_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.timesheets ts
     WHERE ts.id = NEW.timesheet_id
       AND ts.business_id = NEW.business_id
       AND ts.staff_id = NEW.staff_id
  ) THEN
    RAISE EXCEPTION 'Time entry timesheet must belong to the same employee and business.'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS time_entries_tenant_guard ON public.time_entries;
CREATE TRIGGER time_entries_tenant_guard
BEFORE INSERT OR UPDATE ON public.time_entries
FOR EACH ROW EXECUTE FUNCTION public.assert_time_entry_tenant();

CREATE OR REPLACE FUNCTION public.assert_time_off_request_tenant()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.id = NEW.staff_id
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true) = true
  ) THEN
    RAISE EXCEPTION 'Time-off request employee and business must match.'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS time_off_requests_tenant_guard ON public.time_off_requests;
CREATE TRIGGER time_off_requests_tenant_guard
BEFORE INSERT OR UPDATE ON public.time_off_requests
FOR EACH ROW EXECUTE FUNCTION public.assert_time_off_request_tenant();

CREATE OR REPLACE FUNCTION public.assert_timesheet_tenant()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.id = NEW.staff_id
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true) = true
  ) THEN
    RAISE EXCEPTION 'Timesheet employee and business must match.'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS timesheets_tenant_guard ON public.timesheets;
CREATE TRIGGER timesheets_tenant_guard
BEFORE INSERT OR UPDATE ON public.timesheets
FOR EACH ROW EXECUTE FUNCTION public.assert_timesheet_tenant();

-- A staff member may create and edit only their own draft/reopened timesheet.
-- Owners, admins and managers can manage timesheets across their business.
DROP POLICY IF EXISTS timesheets_manageable_by_business ON public.timesheets;
CREATE POLICY timesheets_manageable_by_business
  ON public.timesheets FOR ALL
  USING (
    business_id IN (
      SELECT cs.business_id FROM public.get_current_staff() cs
       WHERE cs.role IN ('owner', 'admin', 'manager') AND COALESCE(cs.is_active, true) = true
    )
  )
  WITH CHECK (
    business_id IN (
      SELECT cs.business_id FROM public.get_current_staff() cs
       WHERE cs.role IN ('owner', 'admin', 'manager') AND COALESCE(cs.is_active, true) = true
    )
  );

DROP POLICY IF EXISTS timesheets_self_insert ON public.timesheets;
CREATE POLICY timesheets_self_insert
  ON public.timesheets FOR INSERT
  WITH CHECK (
    staff_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, true) = true)
    AND status IN ('draft', 'reopened')
  );

DROP POLICY IF EXISTS timesheets_self_update ON public.timesheets;
CREATE POLICY timesheets_self_update
  ON public.timesheets FOR UPDATE
  USING (
    staff_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, true) = true)
    AND status IN ('draft', 'reopened')
  )
  WITH CHECK (
    staff_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, true) = true)
    AND status IN ('draft', 'reopened')
  );

-- Employees may cancel their own pending leave request, but cannot approve or
-- deny it themselves. Approval actions require a business manager role.
DROP POLICY IF EXISTS "Time off update" ON public.time_off_requests;
CREATE POLICY "Time off update"
  ON public.time_off_requests FOR UPDATE
  USING (
    (staff_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, true) = true) AND status = 'pending')
    OR business_id IN (
      SELECT cs.business_id FROM public.get_current_staff() cs
       WHERE cs.role IN ('owner', 'admin', 'manager') AND COALESCE(cs.is_active, true) = true
    )
  )
  WITH CHECK (
    (staff_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, true) = true) AND status IN ('pending', 'cancelled'))
    OR business_id IN (
      SELECT cs.business_id FROM public.get_current_staff() cs
       WHERE cs.role IN ('owner', 'admin', 'manager') AND COALESCE(cs.is_active, true) = true
    )
  );

-- Retire ambiguous legacy signatures. The current UI uses the business-scoped
-- overloads below; old clients must not retain a SECURITY DEFINER bypass.
DROP FUNCTION IF EXISTS public.get_active_time_entry();
DROP FUNCTION IF EXISTS public.get_active_time_entry(uuid);
REVOKE ALL ON FUNCTION public.start_time_tracking(text, uuid, uuid, text[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.stop_time_tracking() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.add_manual_time_entry(text, timestamptz, timestamptz, boolean, text[]) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.request_time_off(text, date, date, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.approve_time_off(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.deny_time_off(uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_time_entries_range(date, date) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.submit_timesheet(uuid, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.decide_timesheet(uuid, text, uuid, text) FROM PUBLIC, anon, authenticated;

-- Business-scoped timer RPCs.
CREATE OR REPLACE FUNCTION public.start_time_tracking(
  p_description text,
  p_task_id uuid,
  p_project_id uuid,
  p_tags text[],
  p_business_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_staff_id uuid;
  v_entry_id uuid;
BEGIN
  v_staff_id := public.require_active_staff_in_business(p_business_id);

  IF p_task_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.tasks t WHERE t.id = p_task_id AND t.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Selected task is not in this workspace.' USING ERRCODE = '42501';
  END IF;

  IF p_project_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.projects p WHERE p.id = p_project_id AND p.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Selected project is not in this workspace.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.time_entries
     SET status = 'stopped', end_time = COALESCE(end_time, NOW()), updated_at = NOW()
   WHERE business_id = p_business_id
     AND staff_id = v_staff_id
     AND status = 'active';

  INSERT INTO public.time_entries (
    business_id, staff_id, task_id, project_id, description, tags, start_time, status
  )
  VALUES (
    p_business_id, v_staff_id, p_task_id, p_project_id, p_description,
    COALESCE(p_tags, '{}'::text[]), NOW(), 'active'
  )
  RETURNING id INTO v_entry_id;

  RETURN v_entry_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.stop_time_tracking(p_business_id uuid)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_staff_id uuid;
  v_duration integer;
BEGIN
  v_staff_id := public.require_active_staff_in_business(p_business_id);

  UPDATE public.time_entries
     SET status = 'stopped', end_time = NOW(), updated_at = NOW()
   WHERE business_id = p_business_id
     AND staff_id = v_staff_id
     AND status = 'active'
  RETURNING FLOOR(EXTRACT(EPOCH FROM (end_time - start_time)) / 60)::integer
       INTO v_duration;

  RETURN COALESCE(v_duration, 0);
END;
$$;

CREATE OR REPLACE FUNCTION public.get_active_time_entry(p_business_id uuid)
RETURNS public.time_entries
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_staff_id uuid;
  v_result public.time_entries;
BEGIN
  v_staff_id := public.require_active_staff_in_business(p_business_id);

  SELECT te.* INTO v_result
    FROM public.time_entries te
   WHERE te.business_id = p_business_id
     AND te.staff_id = v_staff_id
     AND te.status = 'active'
   ORDER BY te.start_time DESC
   LIMIT 1;

  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.add_manual_time_entry(
  p_description text,
  p_start_time timestamptz,
  p_end_time timestamptz,
  p_billable boolean,
  p_tags text[],
  p_business_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_staff_id uuid;
  v_entry_id uuid;
BEGIN
  v_staff_id := public.require_active_staff_in_business(p_business_id);
  IF p_start_time IS NULL OR p_end_time IS NULL OR p_end_time <= p_start_time THEN
    RAISE EXCEPTION 'Manual time entry must have a valid end time after its start time.'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.time_entries (
    business_id, staff_id, description, start_time, end_time,
    is_manual, billable, tags, status
  )
  VALUES (
    p_business_id, v_staff_id, p_description, p_start_time, p_end_time,
    TRUE, COALESCE(p_billable, TRUE), COALESCE(p_tags, '{}'::text[]), 'stopped'
  )
  RETURNING id INTO v_entry_id;

  RETURN v_entry_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.request_time_off(
  p_leave_type text,
  p_start_date date,
  p_end_date date,
  p_reason text,
  p_business_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_staff_id uuid;
  v_request_id uuid;
BEGIN
  v_staff_id := public.require_active_staff_in_business(p_business_id);
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date < p_start_date THEN
    RAISE EXCEPTION 'Time-off end date must be on or after the start date.'
      USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.time_off_requests (
    business_id, staff_id, leave_type, start_date, end_date, total_days, reason
  )
  VALUES (
    p_business_id, v_staff_id, p_leave_type, p_start_date, p_end_date,
    p_end_date - p_start_date + 1, p_reason
  )
  RETURNING id INTO v_request_id;

  RETURN v_request_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.approve_time_off(p_request_id uuid, p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid;
  v_actor_role text;
BEGIN
  v_actor_id := public.require_active_staff_in_business(p_business_id);
  SELECT s.role INTO v_actor_role FROM public.staff s WHERE s.id = v_actor_id;
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only a workspace manager can approve time off.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.time_off_requests
     SET status = 'approved', approved_by = v_actor_id, approved_at = NOW()
   WHERE id = p_request_id AND business_id = p_business_id AND status = 'pending';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending time-off request not found in this workspace.' USING ERRCODE = '42501';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.deny_time_off(p_request_id uuid, p_reason text, p_business_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid;
  v_actor_role text;
BEGIN
  v_actor_id := public.require_active_staff_in_business(p_business_id);
  SELECT s.role INTO v_actor_role FROM public.staff s WHERE s.id = v_actor_id;
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only a workspace manager can deny time off.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.time_off_requests
     SET status = 'denied', denial_reason = p_reason
   WHERE id = p_request_id AND business_id = p_business_id AND status = 'pending';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending time-off request not found in this workspace.' USING ERRCODE = '42501';
  END IF;
END;
$$;

-- Keep timesheet totals tenant-bound and safe for trigger invocation.
CREATE OR REPLACE FUNCTION public.recompute_timesheet_totals(p_timesheet_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_business_id uuid;
  v_staff_id uuid;
  v_minutes integer;
  v_billable_minutes integer;
BEGIN
  SELECT ts.business_id, ts.staff_id
    INTO v_business_id, v_staff_id
    FROM public.timesheets ts
   WHERE ts.id = p_timesheet_id;

  IF NOT FOUND THEN RETURN; END IF;

  SELECT COALESCE(SUM(
    COALESCE(te.manual_minutes,
      CASE WHEN te.end_time IS NOT NULL
        THEN (EXTRACT(EPOCH FROM (te.end_time - te.start_time)) / 60)::integer
        ELSE 0 END)
  ), 0)::integer
    INTO v_minutes
    FROM public.time_entries te
   WHERE te.timesheet_id = p_timesheet_id
     AND te.business_id = v_business_id
     AND te.staff_id = v_staff_id
     AND te.status <> 'discarded';

  SELECT COALESCE(SUM(
    CASE WHEN te.billable THEN
      COALESCE(te.manual_minutes,
        CASE WHEN te.end_time IS NOT NULL
          THEN (EXTRACT(EPOCH FROM (te.end_time - te.start_time)) / 60)::integer
          ELSE 0 END)
    ELSE 0 END
  ), 0)::integer
    INTO v_billable_minutes
    FROM public.time_entries te
   WHERE te.timesheet_id = p_timesheet_id
     AND te.business_id = v_business_id
     AND te.staff_id = v_staff_id
     AND te.status <> 'discarded';

  UPDATE public.timesheets
     SET total_minutes = v_minutes, billable_minutes = v_billable_minutes
   WHERE id = p_timesheet_id
     AND business_id = v_business_id
     AND staff_id = v_staff_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.timesheet_recompute_on_entry_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.timesheet_id IS NOT NULL THEN
      PERFORM public.recompute_timesheet_totals(OLD.timesheet_id);
    END IF;
    RETURN OLD;
  END IF;

  IF TG_OP = 'UPDATE'
     AND OLD.timesheet_id IS NOT NULL
     AND OLD.timesheet_id IS DISTINCT FROM NEW.timesheet_id THEN
    PERFORM public.recompute_timesheet_totals(OLD.timesheet_id);
  END IF;

  IF NEW.timesheet_id IS NOT NULL THEN
    PERFORM public.recompute_timesheet_totals(NEW.timesheet_id);
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.assert_time_entry_tenant() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.assert_time_off_request_tenant() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.assert_timesheet_tenant() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.recompute_timesheet_totals(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.timesheet_recompute_on_entry_change() FROM PUBLIC, anon, authenticated;

-- Submission is atomic: validate ownership, attach the week's entries,
-- recompute totals and create the approval request in one transaction.
CREATE OR REPLACE FUNCTION public.submit_timesheet(
  p_timesheet_id uuid,
  p_submitter_id uuid,
  p_business_id uuid
)
RETURNS TABLE(id uuid, status text, approval_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_staff_id uuid;
  ts public.timesheets;
  v_approval_id uuid;
BEGIN
  v_staff_id := public.require_active_staff_in_business(p_business_id);
  IF p_submitter_id IS DISTINCT FROM v_staff_id THEN
    RAISE EXCEPTION 'Timesheet submitter must be the current workspace employee.'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO ts
    FROM public.timesheets
   WHERE id = p_timesheet_id
     AND business_id = p_business_id
     AND staff_id = v_staff_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found for this employee and workspace.' USING ERRCODE = '42501';
  END IF;
  IF ts.status NOT IN ('draft', 'reopened') THEN
    RAISE EXCEPTION 'Timesheet is not in a submittable state.' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.time_entries te
     WHERE te.business_id = p_business_id
       AND te.staff_id = v_staff_id
       AND te.status = 'active'
       AND te.start_time >= ts.week_start::timestamptz
       AND te.start_time < (ts.week_end + 1)::timestamptz
  ) THEN
    RAISE EXCEPTION 'Stop the running timer before submitting this timesheet.'
      USING ERRCODE = '55000';
  END IF;

  UPDATE public.time_entries
     SET timesheet_id = ts.id
   WHERE business_id = p_business_id
     AND staff_id = v_staff_id
     AND start_time >= ts.week_start::timestamptz
     AND start_time < (ts.week_end + 1)::timestamptz
     AND status <> 'discarded'
     AND (timesheet_id IS NULL OR timesheet_id = ts.id);

  PERFORM public.recompute_timesheet_totals(ts.id);

  INSERT INTO public.approvals (
    business_id, entity_type, entity_id, requester_id,
    current_step, total_steps, status, description
  )
  VALUES (
    p_business_id, 'timesheet', ts.id, v_staff_id, 1, 1, 'pending',
    'Timesheet ' || ts.week_start || ' to ' || ts.week_end
  )
  RETURNING id INTO v_approval_id;

  UPDATE public.timesheets
     SET status = 'submitted', submitted_at = NOW(), approval_id = v_approval_id
   WHERE id = ts.id AND business_id = p_business_id AND staff_id = v_staff_id;

  RETURN QUERY
    SELECT t.id, t.status, t.approval_id
      FROM public.timesheets t
     WHERE t.id = ts.id AND t.business_id = p_business_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.decide_timesheet(
  p_timesheet_id uuid,
  p_decision text,
  p_approver_id uuid,
  p_reason text,
  p_business_id uuid
)
RETURNS TABLE(id uuid, status text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id uuid;
  v_actor_role text;
  ts public.timesheets;
BEGIN
  v_actor_id := public.require_active_staff_in_business(p_business_id);
  IF p_approver_id IS DISTINCT FROM v_actor_id THEN
    RAISE EXCEPTION 'Timesheet approver must be the current workspace employee.'
      USING ERRCODE = '42501';
  END IF;
  SELECT s.role INTO v_actor_role FROM public.staff s WHERE s.id = v_actor_id;
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only a workspace manager can decide a timesheet.'
      USING ERRCODE = '42501';
  END IF;
  IF p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Decision must be approved or rejected.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO ts
    FROM public.timesheets
   WHERE id = p_timesheet_id AND business_id = p_business_id
   FOR UPDATE;

  IF NOT FOUND OR ts.status <> 'submitted' THEN
    RAISE EXCEPTION 'Submitted timesheet not found in this workspace.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.timesheets
     SET status = p_decision,
         approved_by = v_actor_id,
         approved_at = CASE WHEN p_decision = 'approved' THEN NOW() ELSE approved_at END,
         rejection_reason = p_reason
   WHERE id = ts.id AND business_id = p_business_id;

  UPDATE public.approvals
     SET status = p_decision
   WHERE id = ts.approval_id AND business_id = p_business_id;

  IF p_decision = 'rejected' THEN
    UPDATE public.timesheets
       SET status = 'reopened'
     WHERE id = ts.id AND business_id = p_business_id;
  END IF;

  RETURN QUERY
    SELECT t.id, t.status FROM public.timesheets t
     WHERE t.id = ts.id AND t.business_id = p_business_id;
END;
$$;

REVOKE ALL ON FUNCTION public.start_time_tracking(text, uuid, uuid, text[], uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.stop_time_tracking(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_active_time_entry(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.add_manual_time_entry(text, timestamptz, timestamptz, boolean, text[], uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.request_time_off(text, date, date, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.approve_time_off(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.deny_time_off(uuid, text, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.submit_timesheet(uuid, uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.decide_timesheet(uuid, text, uuid, text, uuid) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.start_time_tracking(text, uuid, uuid, text[], uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.stop_time_tracking(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_active_time_entry(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_manual_time_entry(text, timestamptz, timestamptz, boolean, text[], uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_time_off(text, date, date, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_time_off(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.deny_time_off(uuid, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_timesheet(uuid, uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_timesheet(uuid, text, uuid, text, uuid) TO authenticated;
