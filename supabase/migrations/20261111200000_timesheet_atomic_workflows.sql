-- Atomic weekly timesheet submission and approval.

-- Internal totals recomputation is callable only by trusted RPCs/triggers.
-- The original SECURITY DEFINER helper had no fixed search_path.
CREATE OR REPLACE FUNCTION public.recompute_timesheet_totals(p_timesheet_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_staff_id UUID;
  v_minutes INTEGER;
  v_billable_minutes INTEGER;
BEGIN
  SELECT ts.business_id, ts.staff_id
    INTO v_business_id, v_staff_id
  FROM public.timesheets ts
  WHERE ts.id = p_timesheet_id;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  SELECT COALESCE(SUM(
    COALESCE(te.manual_minutes,
      CASE WHEN te.end_time IS NOT NULL
        THEN (EXTRACT(EPOCH FROM (te.end_time - te.start_time)) / 60)::INTEGER
        ELSE 0
      END)
  ), 0)::INTEGER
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
          THEN (EXTRACT(EPOCH FROM (te.end_time - te.start_time)) / 60)::INTEGER
          ELSE 0
        END)
    ELSE 0 END
  ), 0)::INTEGER
  INTO v_billable_minutes
  FROM public.time_entries te
  WHERE te.timesheet_id = p_timesheet_id
    AND te.business_id = v_business_id
    AND te.staff_id = v_staff_id
    AND te.status <> 'discarded';

  UPDATE public.timesheets
  SET total_minutes = v_minutes,
      billable_minutes = v_billable_minutes
  WHERE id = p_timesheet_id
    AND business_id = v_business_id
    AND staff_id = v_staff_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.timesheet_recompute_on_entry_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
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

REVOKE ALL ON FUNCTION public.recompute_timesheet_totals(UUID) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.timesheet_recompute_on_entry_change() FROM PUBLIC, anon, authenticated;


-- Draft creation, entry attachment, roll-up, approval creation and submission
-- happen in one transaction. Direct timesheet writes are not a client API.

CREATE OR REPLACE FUNCTION public.submit_timesheet_for_week(
  p_business_id UUID,
  p_week_start DATE,
  p_week_end DATE
)
RETURNS TABLE (id UUID, status TEXT, approval_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_timesheet public.timesheets%ROWTYPE;
  v_approval_id UUID;
  v_entry_count INTEGER;
  v_timezone TEXT;
  v_start_at TIMESTAMPTZ;
  v_end_at TIMESTAMPTZ;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_business_id IS NULL OR p_week_start IS NULL OR p_week_end IS NULL
     OR p_week_end <> p_week_start + 6
     OR EXTRACT(ISODOW FROM p_week_start) <> 1 THEN
    RAISE EXCEPTION 'Choose a complete Monday-to-Sunday week' USING ERRCODE = '22023';
  END IF;

  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Active membership in the selected business is required' USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(b.timezone, 'Africa/Lagos') INTO v_timezone
  FROM public.businesses b
  WHERE b.id = p_business_id;
  IF v_timezone IS NULL THEN
    RAISE EXCEPTION 'Business timezone is not configured';
  END IF;
  v_start_at := p_week_start::TIMESTAMP AT TIME ZONE v_timezone;
  v_end_at := (p_week_end + 1)::TIMESTAMP AT TIME ZONE v_timezone;

  PERFORM pg_advisory_xact_lock(hashtext(v_actor.id::TEXT), hashtext(p_week_start::TEXT));

  INSERT INTO public.timesheets (business_id, staff_id, week_start, week_end, status)
  VALUES (p_business_id, v_actor.id, p_week_start, p_week_end, 'draft')
  ON CONFLICT (staff_id, week_start) DO NOTHING;

  SELECT ts.* INTO v_timesheet
  FROM public.timesheets ts
  WHERE ts.staff_id = v_actor.id
    AND ts.week_start = p_week_start
    AND ts.business_id = p_business_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet could not be initialized';
  END IF;
  IF v_timesheet.status IS DISTINCT FROM 'draft'
     AND v_timesheet.status IS DISTINCT FROM 'reopened' THEN
    RAISE EXCEPTION 'This week is already submitted or approved';
  END IF;

  PERFORM 1
  FROM public.time_entries te
  WHERE te.staff_id = v_actor.id
    AND te.business_id = p_business_id
    AND te.start_time >= v_start_at
    AND te.start_time < v_end_at
    AND te.status <> 'discarded'
  FOR UPDATE;

  IF EXISTS (
    SELECT 1 FROM public.time_entries te
    WHERE te.staff_id = v_actor.id
      AND te.start_time >= v_start_at
      AND te.start_time < v_end_at
      AND te.status = 'active'
  ) THEN
    RAISE EXCEPTION 'Stop active timers before submitting this week';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.time_entries te
    WHERE te.staff_id = v_actor.id
      AND te.start_time >= v_start_at
      AND te.start_time < v_end_at
      AND te.status <> 'discarded'
      AND te.timesheet_id IS NOT NULL
      AND te.timesheet_id IS DISTINCT FROM v_timesheet.id
  ) THEN
    RAISE EXCEPTION 'One or more time entries are already attached to another timesheet';
  END IF;

  SELECT count(*) INTO v_entry_count
  FROM public.time_entries te
  WHERE te.staff_id = v_actor.id
    AND te.business_id = p_business_id
    AND te.start_time >= v_start_at
    AND te.start_time < v_end_at
    AND te.status <> 'discarded';
  IF v_entry_count = 0 THEN
    RAISE EXCEPTION 'There are no eligible time entries to submit';
  END IF;

  UPDATE public.time_entries te
  SET timesheet_id = v_timesheet.id
  WHERE te.staff_id = v_actor.id
    AND te.business_id = p_business_id
    AND te.start_time >= v_start_at
    AND te.start_time < v_end_at
    AND te.status <> 'discarded'
    AND te.timesheet_id IS NULL;

  PERFORM public.recompute_timesheet_totals(v_timesheet.id);

  INSERT INTO public.approvals (
    business_id, entity_type, entity_id, requester_id,
    current_step, total_steps, status, description
  ) VALUES (
    p_business_id, 'timesheet', v_timesheet.id, v_actor.id,
    1, 1, 'pending',
    'Timesheet ' || p_week_start::TEXT || ' to ' || p_week_end::TEXT
  ) RETURNING id INTO v_approval_id;

  UPDATE public.timesheets
  SET status = 'submitted',
      submitted_at = NOW(),
      approval_id = v_approval_id,
      updated_at = NOW()
  WHERE id = v_timesheet.id;

  RETURN QUERY SELECT v_timesheet.id, 'submitted'::TEXT, v_approval_id;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_timesheet_for_week(UUID, DATE, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_timesheet_for_week(UUID, DATE, DATE) TO authenticated;

-- Keep the previous RPC contract for existing clients, but resolve the caller
-- from the timesheet's business and delegate to the atomic weekly workflow.
CREATE OR REPLACE FUNCTION public.submit_timesheet(
  p_timesheet_id UUID,
  p_submitter_id UUID
)
RETURNS TABLE (id UUID, status TEXT, approval_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_timesheet public.timesheets%ROWTYPE;
  v_actor_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT ts.* INTO v_timesheet
  FROM public.timesheets ts
  WHERE ts.id = p_timesheet_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found';
  END IF;

  SELECT s.id INTO v_actor_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_timesheet.business_id
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor_id IS NULL
     OR v_actor_id IS DISTINCT FROM v_timesheet.staff_id
     OR (p_submitter_id IS NOT NULL AND p_submitter_id IS DISTINCT FROM v_actor_id) THEN
    RAISE EXCEPTION 'You can submit only your own timesheet' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT * FROM public.submit_timesheet_for_week(
    v_timesheet.business_id, v_timesheet.week_start, v_timesheet.week_end
  );
END;
$$;

REVOKE ALL ON FUNCTION public.submit_timesheet(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_timesheet(UUID, UUID) TO authenticated;

-- The only decision path is the approvals engine. It enforces configured
-- authority, separation of duties and writes the approval action atomically.
CREATE OR REPLACE FUNCTION public.decide_timesheet(
  p_timesheet_id UUID,
  p_decision TEXT,
  p_approver_id UUID DEFAULT NULL,
  p_reason TEXT DEFAULT NULL
)
RETURNS TABLE (id UUID, status TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_timesheet public.timesheets%ROWTYPE;
  v_actor public.staff%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Decision must be approved or rejected' USING ERRCODE = '22023';
  END IF;

  SELECT ts.* INTO v_timesheet
  FROM public.timesheets ts
  WHERE ts.id = p_timesheet_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found';
  END IF;
  IF v_timesheet.status IS DISTINCT FROM 'submitted' THEN
    RAISE EXCEPTION 'Only submitted timesheets can be decided';
  END IF;
  IF v_timesheet.approval_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.approvals a
    WHERE a.id = v_timesheet.approval_id
      AND a.business_id = v_timesheet.business_id
      AND a.entity_type = 'timesheet'
      AND a.entity_id = v_timesheet.id
      AND a.status = 'pending'
  ) THEN
    RAISE EXCEPTION 'Timesheet approval record is missing or inconsistent';
  END IF;

  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_timesheet.business_id
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager')
     OR (p_approver_id IS NOT NULL AND p_approver_id IS DISTINCT FROM v_actor.id) THEN
    RAISE EXCEPTION 'Not authorized to decide this timesheet' USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.staff requester
    WHERE requester.id = v_timesheet.staff_id
      AND requester.user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'You cannot decide your own timesheet' USING ERRCODE = '42501';
  END IF;

  PERFORM public.decide_approval_request(
    v_timesheet.approval_id,
    CASE WHEN p_decision = 'approved' THEN 'approve' ELSE 'reject' END,
    p_reason
  );

  RETURN QUERY SELECT ts.id, ts.status
  FROM public.timesheets ts
  WHERE ts.id = p_timesheet_id;
END;
$$;

REVOKE ALL ON FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) TO authenticated;

-- Do not allow direct API writes to timesheet state or links.
ALTER TABLE public.timesheets ENABLE ROW LEVEL SECURITY;
REVOKE INSERT, UPDATE, DELETE ON public.timesheets FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS timesheets_viewable_by_business ON public.timesheets;
DROP POLICY IF EXISTS timesheets_manageable_by_business ON public.timesheets;
DROP POLICY IF EXISTS timesheets_self_update ON public.timesheets;
DROP POLICY IF EXISTS timesheets_self_select ON public.timesheets;
CREATE POLICY timesheets_select_self_or_manager
  ON public.timesheets FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff claimant
      WHERE claimant.id = timesheets.staff_id
        AND claimant.user_id = auth.uid()
        AND COALESCE(claimant.active, TRUE) = TRUE
        AND COALESCE(claimant.is_active, TRUE) = TRUE
    )
    OR EXISTS (
      SELECT 1 FROM public.staff approver
      WHERE approver.user_id = auth.uid()
        AND approver.business_id = timesheets.business_id
        AND approver.role IN ('owner', 'admin', 'manager')
        AND COALESCE(approver.active, TRUE) = TRUE
        AND COALESCE(approver.is_active, TRUE) = TRUE
    )
  );

-- A time entry may only be attached to its owner's draft/reopened timesheet.
-- Once submitted or approved, the linked entries are immutable.
CREATE OR REPLACE FUNCTION public.guard_time_entry_timesheet_state()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_source public.timesheets%ROWTYPE;
  v_target public.timesheets%ROWTYPE;
  v_timezone TEXT;
  v_week_start_at TIMESTAMPTZ;
  v_week_end_at TIMESTAMPTZ;
  v_entry_week_start DATE;
  v_existing_status TEXT;
BEGIN
  IF TG_OP = 'UPDATE' AND (
    NEW.staff_id IS DISTINCT FROM OLD.staff_id
    OR NEW.business_id IS DISTINCT FROM OLD.business_id
  ) THEN
    RAISE EXCEPTION 'Time entry ownership and business cannot be changed';
  END IF;

  IF TG_OP = 'DELETE' THEN
    IF OLD.timesheet_id IS NOT NULL THEN
      SELECT ts.* INTO v_source
      FROM public.timesheets ts
      WHERE ts.id = OLD.timesheet_id;
      IF v_source.status IN ('submitted', 'approved') THEN
        RAISE EXCEPTION 'Time entries on submitted or approved timesheets are locked';
      END IF;
    ELSE
      SELECT COALESCE(b.timezone, 'Africa/Lagos') INTO v_timezone
      FROM public.businesses b WHERE b.id = OLD.business_id;
      v_entry_week_start := date_trunc('week', OLD.start_time AT TIME ZONE v_timezone)::DATE;
      SELECT ts.status INTO v_existing_status
      FROM public.timesheets ts
      WHERE ts.staff_id = OLD.staff_id
        AND ts.business_id = OLD.business_id
        AND ts.week_start = v_entry_week_start;
      IF v_existing_status IN ('submitted', 'approved') THEN
        RAISE EXCEPTION 'This week is already submitted or approved; ask an approver to reopen it';
      END IF;
    END IF;
    RETURN OLD;
  END IF;

  IF TG_OP = 'UPDATE' AND OLD.timesheet_id IS NOT NULL THEN
    SELECT ts.* INTO v_source
    FROM public.timesheets ts
    WHERE ts.id = OLD.timesheet_id;
    IF v_source.status IN ('submitted', 'approved') THEN
      RAISE EXCEPTION 'Time entries on submitted or approved timesheets are locked';
    END IF;
  END IF;

  IF NEW.timesheet_id IS NOT NULL THEN
    SELECT ts.* INTO v_target
    FROM public.timesheets ts
    WHERE ts.id = NEW.timesheet_id;
    IF NOT FOUND
       OR v_target.staff_id IS DISTINCT FROM NEW.staff_id
       OR v_target.business_id IS DISTINCT FROM NEW.business_id THEN
      RAISE EXCEPTION 'Timesheet must belong to the same employee and business';
    END IF;
    IF v_target.status IS DISTINCT FROM 'draft'
       AND v_target.status IS DISTINCT FROM 'reopened' THEN
      RAISE EXCEPTION 'Time entries can only be attached to draft or reopened timesheets';
    END IF;

    SELECT COALESCE(b.timezone, 'Africa/Lagos') INTO v_timezone
    FROM public.businesses b
    WHERE b.id = v_target.business_id;
    v_week_start_at := v_target.week_start::TIMESTAMP AT TIME ZONE v_timezone;
    v_week_end_at := (v_target.week_end + 1)::TIMESTAMP AT TIME ZONE v_timezone;
    IF NEW.start_time < v_week_start_at OR NEW.start_time >= v_week_end_at THEN
      RAISE EXCEPTION 'Time entry must fall within the timesheet week';
    END IF;
  END IF;

  IF NEW.timesheet_id IS NULL THEN
    SELECT COALESCE(b.timezone, 'Africa/Lagos') INTO v_timezone
    FROM public.businesses b WHERE b.id = NEW.business_id;
    v_entry_week_start := date_trunc('week', NEW.start_time AT TIME ZONE v_timezone)::DATE;
    SELECT ts.status INTO v_existing_status
    FROM public.timesheets ts
    WHERE ts.staff_id = NEW.staff_id
      AND ts.business_id = NEW.business_id
      AND ts.week_start = v_entry_week_start;
    IF v_existing_status IN ('submitted', 'approved') THEN
      RAISE EXCEPTION 'This week is already submitted or approved; ask an approver to reopen it';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS time_entries_guard_timesheet_state ON public.time_entries;
CREATE TRIGGER time_entries_guard_timesheet_state
  BEFORE INSERT OR UPDATE OR DELETE ON public.time_entries
  FOR EACH ROW EXECUTE FUNCTION public.guard_time_entry_timesheet_state();
REVOKE ALL ON FUNCTION public.guard_time_entry_timesheet_state() FROM PUBLIC, anon, authenticated;
