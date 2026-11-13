-- Time tracking, time off, and timesheet authorization must be bound to
-- the caller's exact active staff membership and business. The previous
-- timesheets_manageable_by_business policy allowed every authenticated user
-- to manage every tenant's timesheets (and was only partially narrowed later).

-- Remove the original scalar-membership and broad-business policies.
DROP POLICY IF EXISTS "Time entries view own" ON public.time_entries;
DROP POLICY IF EXISTS "Time entries view business" ON public.time_entries;
DROP POLICY IF EXISTS "Time entries manage" ON public.time_entries;
DROP POLICY IF EXISTS "Time blocks view" ON public.time_blocks;
DROP POLICY IF EXISTS "Time blocks manage" ON public.time_blocks;
DROP POLICY IF EXISTS "Daily summaries view" ON public.daily_time_summaries;
DROP POLICY IF EXISTS "Time off view own" ON public.time_off_requests;
DROP POLICY IF EXISTS "Time off view business" ON public.time_off_requests;
DROP POLICY IF EXISTS "Time off create" ON public.time_off_requests;
DROP POLICY IF EXISTS "Time off update" ON public.time_off_requests;
DROP POLICY IF EXISTS timesheets_viewable_by_business ON public.timesheets;
DROP POLICY IF EXISTS timesheets_manageable_by_business ON public.timesheets;
DROP POLICY IF EXISTS timesheets_self_select ON public.timesheets;
DROP POLICY IF EXISTS timesheets_self_update ON public.timesheets;

-- Time entries: self access is tied to the exact staff row and business.
-- Managers can view/manage entries only inside their own active business.
CREATE POLICY time_entries_select_own
  ON public.time_entries FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_entries.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_entries.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY time_entries_select_manager
  ON public.time_entries FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = time_entries.business_id
        AND s.is_active IS TRUE
        AND s.role IN ('owner', 'admin', 'manager')
    )
  );

CREATE POLICY time_entries_insert_own
  ON public.time_entries FOR INSERT
  WITH CHECK (
    time_entries.timesheet_id IS NULL
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_entries.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_entries.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY time_entries_insert_manager
  ON public.time_entries FOR INSERT
  WITH CHECK (
    time_entries.timesheet_id IS NULL
    AND EXISTS (
      SELECT 1 FROM public.staff actor
      JOIN public.staff target
        ON target.id = time_entries.staff_id
       AND target.business_id = time_entries.business_id
       AND target.is_active IS TRUE
      WHERE actor.user_id = auth.uid()
        AND actor.business_id = time_entries.business_id
        AND actor.is_active IS TRUE
        AND actor.role IN ('owner', 'admin', 'manager')
    )
  );

CREATE POLICY time_entries_update_own
  ON public.time_entries FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_entries.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_entries.business_id
        AND s.is_active IS TRUE
    )
    AND (
      time_entries.timesheet_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.timesheets ts
        WHERE ts.id = time_entries.timesheet_id
          AND ts.business_id = time_entries.business_id
          AND ts.staff_id = time_entries.staff_id
          AND ts.status IN ('draft', 'reopened')
          AND time_entries.start_time::date BETWEEN ts.week_start AND ts.week_end
      )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_entries.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_entries.business_id
        AND s.is_active IS TRUE
    )
    AND (
      time_entries.timesheet_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.timesheets ts
        WHERE ts.id = time_entries.timesheet_id
          AND ts.business_id = time_entries.business_id
          AND ts.staff_id = time_entries.staff_id
          AND ts.status IN ('draft', 'reopened')
      )
    )
  );

CREATE POLICY time_entries_update_manager
  ON public.time_entries FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.staff actor
      WHERE actor.user_id = auth.uid()
        AND actor.business_id = time_entries.business_id
        AND actor.is_active IS TRUE
        AND actor.role IN ('owner', 'admin', 'manager')
    )
    AND (
      time_entries.timesheet_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.timesheets ts
        WHERE ts.id = time_entries.timesheet_id
          AND ts.business_id = time_entries.business_id
          AND ts.staff_id = time_entries.staff_id
          AND ts.status IN ('draft', 'reopened')
      )
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff actor
      JOIN public.staff target
        ON target.id = time_entries.staff_id
       AND target.business_id = time_entries.business_id
       AND target.is_active IS TRUE
      WHERE actor.user_id = auth.uid()
        AND actor.business_id = time_entries.business_id
        AND actor.is_active IS TRUE
        AND actor.role IN ('owner', 'admin', 'manager')
    )
    AND (
      time_entries.timesheet_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.timesheets ts
        WHERE ts.id = time_entries.timesheet_id
          AND ts.business_id = time_entries.business_id
          AND ts.staff_id = time_entries.staff_id
          AND ts.status IN ('draft', 'reopened')
      )
    )
  );

CREATE POLICY time_entries_delete_own
  ON public.time_entries FOR DELETE
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_entries.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_entries.business_id
        AND s.is_active IS TRUE
    )
    AND (
      time_entries.timesheet_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.timesheets ts
        WHERE ts.id = time_entries.timesheet_id
          AND ts.business_id = time_entries.business_id
          AND ts.staff_id = time_entries.staff_id
          AND ts.status IN ('draft', 'reopened')
      )
    )
  );

CREATE POLICY time_entries_delete_manager
  ON public.time_entries FOR DELETE
  USING (
    EXISTS (
      SELECT 1 FROM public.staff actor
      WHERE actor.user_id = auth.uid()
        AND actor.business_id = time_entries.business_id
        AND actor.is_active IS TRUE
        AND actor.role IN ('owner', 'admin', 'manager')
    )
    AND (
      time_entries.timesheet_id IS NULL
      OR EXISTS (
        SELECT 1 FROM public.timesheets ts
        WHERE ts.id = time_entries.timesheet_id
          AND ts.business_id = time_entries.business_id
          AND ts.staff_id = time_entries.staff_id
          AND ts.status IN ('draft', 'reopened')
      )
    )
  );

-- Time blocks: both actor and target staff must belong to the same business.
CREATE POLICY time_blocks_select_own
  ON public.time_blocks FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_blocks.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_blocks.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY time_blocks_select_manager
  ON public.time_blocks FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = time_blocks.business_id
        AND s.is_active IS TRUE
        AND s.role IN ('owner', 'admin', 'manager')
    )
  );

CREATE POLICY time_blocks_insert_own
  ON public.time_blocks FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_blocks.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_blocks.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY time_blocks_insert_manager
  ON public.time_blocks FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff actor
      JOIN public.staff target
        ON target.id = time_blocks.staff_id
       AND target.business_id = time_blocks.business_id
       AND target.is_active IS TRUE
      WHERE actor.user_id = auth.uid()
        AND actor.business_id = time_blocks.business_id
        AND actor.is_active IS TRUE
        AND actor.role IN ('owner', 'admin', 'manager')
    )
  );

CREATE POLICY time_blocks_update_own
  ON public.time_blocks FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_blocks.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_blocks.business_id
        AND s.is_active IS TRUE
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_blocks.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_blocks.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY time_blocks_update_manager
  ON public.time_blocks FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM public.staff actor
      WHERE actor.user_id = auth.uid()
        AND actor.business_id = time_blocks.business_id
        AND actor.is_active IS TRUE
        AND actor.role IN ('owner', 'admin', 'manager')
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff actor
      JOIN public.staff target
        ON target.id = time_blocks.staff_id
       AND target.business_id = time_blocks.business_id
       AND target.is_active IS TRUE
      WHERE actor.user_id = auth.uid()
        AND actor.business_id = time_blocks.business_id
        AND actor.is_active IS TRUE
        AND actor.role IN ('owner', 'admin', 'manager')
    )
  );

CREATE POLICY time_blocks_delete_own
  ON public.time_blocks FOR DELETE
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_blocks.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_blocks.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY time_blocks_delete_manager
  ON public.time_blocks FOR DELETE
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = time_blocks.business_id
        AND s.is_active IS TRUE
        AND s.role IN ('owner', 'admin', 'manager')
    )
  );

-- Daily summaries are read-only to clients; only their own rows or same-
-- business managers are visible.
CREATE POLICY daily_summaries_select_own
  ON public.daily_time_summaries FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = daily_time_summaries.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = daily_time_summaries.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY daily_summaries_select_manager
  ON public.daily_time_summaries FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = daily_time_summaries.business_id
        AND s.is_active IS TRUE
        AND s.role IN ('owner', 'admin', 'manager')
    )
  );

-- Time-off requests are scoped to the request's business. Staff may submit
-- and cancel their own pending requests; managers may approve/deny within
-- their own business only.
CREATE POLICY time_off_requests_select_own
  ON public.time_off_requests FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_off_requests.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_off_requests.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY time_off_requests_select_manager
  ON public.time_off_requests FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = time_off_requests.business_id
        AND s.is_active IS TRUE
        AND s.role IN ('owner', 'admin', 'manager')
    )
  );

CREATE POLICY time_off_requests_insert_own
  ON public.time_off_requests FOR INSERT
  WITH CHECK (
    status = 'pending'
    AND approved_by IS NULL
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_off_requests.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_off_requests.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY time_off_requests_update_own
  ON public.time_off_requests FOR UPDATE
  USING (
    status = 'pending'
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_off_requests.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_off_requests.business_id
        AND s.is_active IS TRUE
    )
  )
  WITH CHECK (
    status IN ('pending', 'cancelled')
    AND approved_by IS NULL
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = time_off_requests.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = time_off_requests.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY time_off_requests_update_manager
  ON public.time_off_requests FOR UPDATE
  USING (
    status = 'pending'
    AND EXISTS (
      SELECT 1 FROM public.staff actor
      WHERE actor.user_id = auth.uid()
        AND actor.business_id = time_off_requests.business_id
        AND actor.is_active IS TRUE
        AND actor.role IN ('owner', 'admin', 'manager')
    )
  )
  WITH CHECK (
    status IN ('pending', 'approved', 'denied')
    AND EXISTS (
      SELECT 1 FROM public.staff target
      WHERE target.id = time_off_requests.staff_id
        AND target.business_id = time_off_requests.business_id
        AND target.is_active IS TRUE
    )
    AND (
      approved_by IS NULL
      OR EXISTS (
        SELECT 1 FROM public.staff actor
        WHERE actor.id = time_off_requests.approved_by
          AND actor.user_id = auth.uid()
          AND actor.business_id = time_off_requests.business_id
          AND actor.is_active IS TRUE
          AND actor.role IN ('owner', 'admin', 'manager')
      )
    )
    AND EXISTS (
      SELECT 1 FROM public.staff actor
      WHERE actor.user_id = auth.uid()
        AND actor.business_id = time_off_requests.business_id
        AND actor.is_active IS TRUE
        AND actor.role IN ('owner', 'admin', 'manager')
    )
  );

-- Timesheets: users can read their own; managers can read within their
-- business. Client writes are RPC-only to protect approval state and totals.
CREATE POLICY timesheets_select_own
  ON public.timesheets FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = timesheets.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = timesheets.business_id
        AND s.is_active IS TRUE
    )
  );

CREATE POLICY timesheets_select_manager
  ON public.timesheets FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = timesheets.business_id
        AND s.is_active IS TRUE
        AND s.role IN ('owner', 'admin', 'manager')
    )
  );

REVOKE INSERT, UPDATE, DELETE ON public.timesheets FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.timesheets TO authenticated;

-- Keep tenant and staff identity immutable across timekeeping updates,
-- and validate every optional relation against the same business.
CREATE OR REPLACE FUNCTION public.guard_timekeeping_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP = 'UPDATE'
     AND (NEW.business_id IS DISTINCT FROM OLD.business_id
       OR NEW.staff_id IS DISTINCT FROM OLD.staff_id) THEN
    RAISE EXCEPTION 'Timekeeping business and staff identity are immutable'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = NEW.staff_id
      AND s.business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Timekeeping staff member must belong to the row business'
      USING ERRCODE = '23514';
  END IF;

  IF TG_TABLE_NAME IN ('time_entries', 'time_blocks') THEN
    IF NEW.task_id IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM public.tasks t
      WHERE t.id = NEW.task_id AND t.business_id = NEW.business_id
    ) THEN
      RAISE EXCEPTION 'Timekeeping task must belong to the row business'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.project_id IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM public.projects p
      WHERE p.id = NEW.project_id AND p.business_id = NEW.business_id
    ) THEN
      RAISE EXCEPTION 'Timekeeping project must belong to the row business'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  IF TG_TABLE_NAME = 'time_entries' THEN
    IF NEW.timesheet_id IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM public.timesheets ts
      WHERE ts.id = NEW.timesheet_id
        AND ts.business_id = NEW.business_id
        AND ts.staff_id = NEW.staff_id
        AND NEW.start_time::date BETWEEN ts.week_start AND ts.week_end
    ) THEN
      RAISE EXCEPTION 'Time entry timesheet must belong to the same staff member and business'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  IF TG_TABLE_NAME = 'time_off_requests' THEN
    IF NEW.approved_by IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM public.staff approver
      WHERE approver.id = NEW.approved_by
        AND approver.business_id = NEW.business_id
    ) THEN
      RAISE EXCEPTION 'Time-off approver must belong to the request business'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS time_entries_scope_guard ON public.time_entries;
CREATE TRIGGER time_entries_scope_guard
  BEFORE INSERT OR UPDATE ON public.time_entries
  FOR EACH ROW EXECUTE FUNCTION public.guard_timekeeping_scope();

DROP TRIGGER IF EXISTS time_blocks_scope_guard ON public.time_blocks;
CREATE TRIGGER time_blocks_scope_guard
  BEFORE INSERT OR UPDATE ON public.time_blocks
  FOR EACH ROW EXECUTE FUNCTION public.guard_timekeeping_scope();

DROP TRIGGER IF EXISTS time_off_requests_scope_guard ON public.time_off_requests;
CREATE TRIGGER time_off_requests_scope_guard
  BEFORE INSERT OR UPDATE ON public.time_off_requests
  FOR EACH ROW EXECUTE FUNCTION public.guard_timekeeping_scope();

REVOKE ALL ON FUNCTION public.guard_timekeeping_scope() FROM PUBLIC, anon, authenticated;

-- Resolve the active timer only for the exact staff identity supplied by the
-- authenticated user. The legacy no-argument overload fails closed when the
-- caller has multiple active business memberships.
CREATE OR REPLACE FUNCTION public.get_active_time_entry()
RETURNS TABLE (
  id uuid,
  description text,
  start_time timestamptz,
  task_id uuid,
  project_id uuid
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_count bigint;
  v_staff_id uuid;
  v_business_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.is_active IS TRUE;

  IF v_count <> 1 THEN
    RETURN;
  END IF;

  SELECT s.id, s.business_id
    INTO v_staff_id, v_business_id
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.is_active IS TRUE;

  RETURN QUERY
  SELECT te.id, te.description, te.start_time, te.task_id, te.project_id
  FROM public.time_entries te
  WHERE te.staff_id = v_staff_id
    AND te.business_id = v_business_id
    AND te.status = 'active'
  ORDER BY te.start_time DESC
  LIMIT 1;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_active_time_entry(p_staff_id uuid)
RETURNS TABLE (
  id uuid,
  description text,
  start_time timestamptz,
  task_id uuid,
  project_id uuid
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_staff_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated staff identity is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.user_id = auth.uid()
    AND s.is_active IS TRUE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Staff identity does not belong to the authenticated user'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT te.id, te.description, te.start_time, te.task_id, te.project_id
  FROM public.time_entries te
  WHERE te.staff_id = p_staff_id
    AND te.business_id = v_business_id
    AND te.status = 'active'
  ORDER BY te.start_time DESC
  LIMIT 1;
END;
$function$;

DROP FUNCTION IF EXISTS public.start_time_tracking(text, uuid, uuid, text[]);
CREATE OR REPLACE FUNCTION public.start_time_tracking(
  p_staff_id uuid,
  p_description text DEFAULT NULL,
  p_task_id uuid DEFAULT NULL,
  p_project_id uuid DEFAULT NULL,
  p_tags text[] DEFAULT '{}'
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id uuid;
  v_entry_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_staff_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated staff identity is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.user_id = auth.uid()
    AND s.is_active IS TRUE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Staff identity does not belong to the authenticated user'
      USING ERRCODE = '42501';
  END IF;

  IF p_task_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.tasks t
    WHERE t.id = p_task_id AND t.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Task is outside the active business'
      USING ERRCODE = '42501';
  END IF;

  IF p_project_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.projects p
    WHERE p.id = p_project_id AND p.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Project is outside the active business'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.time_entries
  SET status = 'stopped', end_time = now()
  WHERE staff_id = p_staff_id
    AND business_id = v_business_id
    AND status = 'active';

  INSERT INTO public.time_entries (
    business_id, staff_id, task_id, project_id, description, tags, start_time, status
  ) VALUES (
    v_business_id, p_staff_id, p_task_id, p_project_id, p_description, p_tags, now(), 'active'
  )
  RETURNING id INTO v_entry_id;

  RETURN v_entry_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.stop_time_tracking(p_staff_id uuid)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id uuid;
  v_duration integer;
BEGIN
  IF auth.uid() IS NULL OR p_staff_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated staff identity is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.user_id = auth.uid()
    AND s.is_active IS TRUE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Staff identity does not belong to the authenticated user'
      USING ERRCODE = '42501';
  END IF;

  WITH stopped AS (
    UPDATE public.time_entries
    SET status = 'stopped', end_time = now()
    WHERE staff_id = p_staff_id
      AND business_id = v_business_id
      AND status = 'active'
    RETURNING duration_minutes
  )
  SELECT COALESCE(sum(duration_minutes), 0)::integer
    INTO v_duration
  FROM stopped;

  RETURN COALESCE(v_duration, 0);
END;
$function$;

CREATE OR REPLACE FUNCTION public.stop_time_tracking()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_count bigint;
  v_staff_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.is_active IS TRUE;

  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Business-specific staff identity is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.is_active IS TRUE;

  RETURN public.stop_time_tracking(v_staff_id);
END;
$function$;

DROP FUNCTION IF EXISTS public.add_manual_time_entry(text, timestamptz, timestamptz, boolean, text[]);
CREATE OR REPLACE FUNCTION public.add_manual_time_entry(
  p_staff_id uuid,
  p_description text,
  p_start_time timestamptz,
  p_end_time timestamptz,
  p_billable boolean DEFAULT TRUE,
  p_tags text[] DEFAULT '{}'
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id uuid;
  v_entry_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_staff_id IS NULL
     OR p_start_time IS NULL OR p_end_time IS NULL
     OR p_end_time <= p_start_time THEN
    RAISE EXCEPTION 'Valid authenticated staff identity and time range are required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.user_id = auth.uid()
    AND s.is_active IS TRUE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Staff identity does not belong to the authenticated user'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.time_entries (
    business_id, staff_id, description, start_time, end_time,
    is_manual, billable, tags, status
  ) VALUES (
    v_business_id, p_staff_id, p_description, p_start_time, p_end_time,
    TRUE, COALESCE(p_billable, TRUE), COALESCE(p_tags, '{}'), 'stopped'
  )
  RETURNING id INTO v_entry_id;

  RETURN v_entry_id;
END;
$function$;

DROP FUNCTION IF EXISTS public.get_time_entries_range(date, date);
CREATE OR REPLACE FUNCTION public.get_time_entries_range(
  p_staff_id uuid,
  p_start_date date,
  p_end_date date
)
RETURNS TABLE (
  id uuid,
  description text,
  start_time timestamptz,
  end_time timestamptz,
  duration_minutes integer,
  billable boolean,
  tags text[],
  task_title text,
  project_name text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_staff_id IS NULL OR p_start_date IS NULL
     OR p_end_date IS NULL OR p_end_date < p_start_date THEN
    RAISE EXCEPTION 'Valid staff identity and date range are required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.user_id = auth.uid()
    AND s.is_active IS TRUE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Staff identity does not belong to the authenticated user'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT te.id, te.description, te.start_time, te.end_time,
         te.duration_minutes::integer, te.billable, te.tags,
         t.title, p.name
  FROM public.time_entries te
  LEFT JOIN public.tasks t
    ON t.id = te.task_id AND t.business_id = v_business_id
  LEFT JOIN public.projects p
    ON p.id = te.project_id AND p.business_id = v_business_id
  WHERE te.staff_id = p_staff_id
    AND te.business_id = v_business_id
    AND te.start_time::date BETWEEN p_start_date AND p_end_date
    AND te.status = 'stopped'
  ORDER BY te.start_time DESC;
END;
$function$;

DROP FUNCTION IF EXISTS public.request_time_off(text, date, date, text);
CREATE OR REPLACE FUNCTION public.request_time_off(
  p_staff_id uuid,
  p_leave_type text,
  p_start_date date,
  p_end_date date,
  p_reason text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id uuid;
  v_request_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_staff_id IS NULL
     OR p_start_date IS NULL OR p_end_date IS NULL
     OR p_end_date < p_start_date THEN
    RAISE EXCEPTION 'Valid authenticated staff identity and leave dates are required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.user_id = auth.uid()
    AND s.is_active IS TRUE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Staff identity does not belong to the authenticated user'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.time_off_requests (
    business_id, staff_id, leave_type, start_date, end_date, total_days, reason
  ) VALUES (
    v_business_id, p_staff_id, p_leave_type, p_start_date, p_end_date,
    p_end_date - p_start_date + 1, p_reason
  )
  RETURNING id INTO v_request_id;

  RETURN v_request_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.approve_time_off(p_request_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request public.time_off_requests%rowtype;
  v_approver_id uuid;
  v_count bigint;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT r.* INTO v_request
  FROM public.time_off_requests r
  WHERE r.id = p_request_id
  FOR UPDATE;

  IF NOT FOUND OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Pending time-off request not found';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_request.business_id
    AND s.is_active IS TRUE
    AND s.role IN ('owner', 'admin', 'manager');

  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Authorized manager membership in the request business is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_approver_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_request.business_id
    AND s.is_active IS TRUE
    AND s.role IN ('owner', 'admin', 'manager');

  IF v_approver_id = v_request.staff_id THEN
    RAISE EXCEPTION 'A staff member cannot approve their own time-off request'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.time_off_requests
  SET status = 'approved', approved_by = v_approver_id, approved_at = now()
  WHERE id = p_request_id AND business_id = v_request.business_id AND status = 'pending';
END;
$function$;

CREATE OR REPLACE FUNCTION public.deny_time_off(p_request_id uuid, p_reason text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request public.time_off_requests%rowtype;
  v_approver_id uuid;
  v_count bigint;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT r.* INTO v_request
  FROM public.time_off_requests r
  WHERE r.id = p_request_id
  FOR UPDATE;

  IF NOT FOUND OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Pending time-off request not found';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_request.business_id
    AND s.is_active IS TRUE
    AND s.role IN ('owner', 'admin', 'manager');

  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Authorized manager membership in the request business is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_approver_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_request.business_id
    AND s.is_active IS TRUE
    AND s.role IN ('owner', 'admin', 'manager');

  IF v_approver_id = v_request.staff_id THEN
    RAISE EXCEPTION 'A staff member cannot deny their own time-off request'
      USING ERRCODE = '42501';
  END IF;

  UPDATE public.time_off_requests
  SET status = 'denied', denial_reason = p_reason,
      approved_by = v_approver_id, approved_at = now()
  WHERE id = p_request_id AND business_id = v_request.business_id AND status = 'pending';
END;
$function$;

-- Timesheet writes are performed through validated RPCs only.
CREATE OR REPLACE FUNCTION public.upsert_timesheet_draft(
  p_staff_id uuid,
  p_week_start date,
  p_week_end date
)
RETURNS TABLE(id uuid, status text, total_minutes integer, billable_minutes integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_business_id uuid;
  v_timesheet public.timesheets%rowtype;
BEGIN
  IF auth.uid() IS NULL OR p_staff_id IS NULL
     OR p_week_start IS NULL OR p_week_end IS NULL
     OR p_week_end <> p_week_start + 6
     OR EXTRACT(ISODOW FROM p_week_start) <> 1 THEN
    RAISE EXCEPTION 'Valid staff identity and timesheet period are required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.user_id = auth.uid()
    AND s.is_active IS TRUE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Staff identity does not belong to the authenticated user'
      USING ERRCODE = '42501';
  END IF;

  SELECT ts.* INTO v_timesheet
  FROM public.timesheets ts
  WHERE ts.staff_id = p_staff_id
    AND ts.business_id = v_business_id
    AND ts.week_start = p_week_start
  FOR UPDATE;

  IF FOUND THEN
    IF v_timesheet.status NOT IN ('draft', 'reopened') THEN
      RAISE EXCEPTION 'Submitted or approved timesheets cannot be edited';
    END IF;
    UPDATE public.timesheets
    SET week_end = p_week_end, status = 'draft', updated_at = now()
    WHERE id = v_timesheet.id;
  ELSE
    INSERT INTO public.timesheets (
      business_id, staff_id, week_start, week_end, status
    ) VALUES (
      v_business_id, p_staff_id, p_week_start, p_week_end, 'draft'
    )
    RETURNING * INTO v_timesheet;
  END IF;

  RETURN QUERY
  SELECT ts.id, ts.status, ts.total_minutes, ts.billable_minutes
  FROM public.timesheets ts
  WHERE ts.id = v_timesheet.id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.recompute_timesheet_totals(p_timesheet_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_minutes integer;
  v_billable_minutes integer;
BEGIN
  SELECT COALESCE(SUM(
    COALESCE(te.manual_minutes,
      CASE WHEN te.end_time IS NOT NULL
        THEN (EXTRACT(EPOCH FROM (te.end_time - te.start_time)) / 60)::integer
        ELSE 0
      END)
  ), 0)
  INTO v_minutes
  FROM public.time_entries te
  WHERE te.timesheet_id = p_timesheet_id
    AND te.status <> 'discarded';

  SELECT COALESCE(SUM(
    CASE WHEN te.billable THEN
      COALESCE(te.manual_minutes,
        CASE WHEN te.end_time IS NOT NULL
          THEN (EXTRACT(EPOCH FROM (te.end_time - te.start_time)) / 60)::integer
          ELSE 0
        END)
    ELSE 0 END
  ), 0)
  INTO v_billable_minutes
  FROM public.time_entries te
  WHERE te.timesheet_id = p_timesheet_id
    AND te.status <> 'discarded';

  UPDATE public.timesheets
  SET total_minutes = v_minutes, billable_minutes = v_billable_minutes
  WHERE id = p_timesheet_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.timesheet_recompute_on_entry_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.timesheet_id IS NOT NULL THEN
      PERFORM public.recompute_timesheet_totals(OLD.timesheet_id);
    END IF;
  ELSE
    IF NEW.timesheet_id IS NOT NULL THEN
      PERFORM public.recompute_timesheet_totals(NEW.timesheet_id);
    END IF;
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$function$;

CREATE OR REPLACE FUNCTION public.submit_timesheet(p_timesheet_id uuid, p_submitter_id uuid)
RETURNS TABLE(id uuid, status text, approval_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_timesheet public.timesheets%rowtype;
  v_membership_count bigint;
  v_approval_id uuid;
BEGIN
  IF auth.uid() IS NULL OR p_timesheet_id IS NULL OR p_submitter_id IS NULL THEN
    RAISE EXCEPTION 'Authenticated timesheet submitter is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT ts.* INTO v_timesheet
  FROM public.timesheets ts
  WHERE ts.id = p_timesheet_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found';
  END IF;

  SELECT count(*) INTO v_membership_count
  FROM public.staff s
  WHERE s.id = p_submitter_id
    AND s.user_id = auth.uid()
    AND s.business_id = v_timesheet.business_id
    AND s.is_active IS TRUE;

  IF v_membership_count <> 1 OR v_timesheet.staff_id <> p_submitter_id THEN
    RAISE EXCEPTION 'Timesheet must belong to the authenticated staff member'
      USING ERRCODE = '42501';
  END IF;

  IF v_timesheet.status NOT IN ('draft', 'reopened') THEN
    RAISE EXCEPTION 'Timesheet is not in a submittable state';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.time_entries te
    WHERE te.timesheet_id = p_timesheet_id
      AND te.staff_id = v_timesheet.staff_id
      AND te.business_id = v_timesheet.business_id
      AND te.status <> 'discarded'
  ) THEN
    RAISE EXCEPTION 'A timesheet must contain at least one valid time entry';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.time_entries te
    WHERE te.timesheet_id = p_timesheet_id
      AND (te.staff_id <> v_timesheet.staff_id
        OR te.business_id <> v_timesheet.business_id
        OR te.start_time::date NOT BETWEEN v_timesheet.week_start AND v_timesheet.week_end)
  ) THEN
    RAISE EXCEPTION 'Timesheet contains an entry outside its staff, business, or week'
      USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.time_entries te
    WHERE te.timesheet_id = p_timesheet_id
      AND (te.status = 'active' OR te.end_time IS NULL)
  ) THEN
    RAISE EXCEPTION 'Stop active timers before submitting the timesheet';
  END IF;

  PERFORM public.recompute_timesheet_totals(p_timesheet_id);

  INSERT INTO public.approvals (
    business_id, entity_type, entity_id, requester_id,
    current_step, total_steps, status, description
  ) VALUES (
    v_timesheet.business_id, 'timesheet', v_timesheet.id, p_submitter_id,
    1, 1, 'pending',
    'Timesheet ' || v_timesheet.week_start || ' to ' || v_timesheet.week_end
  )
  RETURNING id INTO v_approval_id;

  UPDATE public.timesheets
  SET status = 'submitted', submitted_at = now(), approval_id = v_approval_id
  WHERE id = p_timesheet_id AND business_id = v_timesheet.business_id;

  UPDATE public.time_entries
  SET status = 'stopped'
  WHERE timesheet_id = p_timesheet_id
    AND staff_id = v_timesheet.staff_id
    AND business_id = v_timesheet.business_id;

  RETURN QUERY
  SELECT ts.id, ts.status, ts.approval_id
  FROM public.timesheets ts
  WHERE ts.id = p_timesheet_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.decide_timesheet(
  p_timesheet_id uuid,
  p_decision text,
  p_approver_id uuid,
  p_reason text DEFAULT NULL
)
RETURNS TABLE(id uuid, status text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_timesheet public.timesheets%rowtype;
  v_approver_count bigint;
  v_approval_count bigint;
BEGIN
  IF auth.uid() IS NULL OR p_timesheet_id IS NULL OR p_approver_id IS NULL
     OR p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Valid authenticated timesheet decision is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT ts.* INTO v_timesheet
  FROM public.timesheets ts
  WHERE ts.id = p_timesheet_id
  FOR UPDATE;

  IF NOT FOUND OR v_timesheet.status <> 'submitted' THEN
    RAISE EXCEPTION 'Only submitted timesheets can be decided';
  END IF;

  SELECT count(*) INTO v_approver_count
  FROM public.staff s
  WHERE s.id = p_approver_id
    AND s.user_id = auth.uid()
    AND s.business_id = v_timesheet.business_id
    AND s.is_active IS TRUE
    AND s.role IN ('owner', 'admin', 'manager');

  IF v_approver_count <> 1 OR p_approver_id = v_timesheet.staff_id THEN
    RAISE EXCEPTION 'An authorized non-requesting manager in the same business is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT count(*) INTO v_approval_count
  FROM public.approvals a
  WHERE a.id = v_timesheet.approval_id
    AND a.business_id = v_timesheet.business_id
    AND a.entity_type = 'timesheet'
    AND a.entity_id = v_timesheet.id
    AND a.status = 'pending';

  IF v_approval_count <> 1 THEN
    RAISE EXCEPTION 'Pending timesheet approval record is missing';
  END IF;

  UPDATE public.timesheets
  SET status = p_decision,
      approved_by = p_approver_id,
      approved_at = CASE WHEN p_decision = 'approved' THEN now() ELSE NULL END,
      rejection_reason = CASE WHEN p_decision = 'rejected' THEN p_reason ELSE NULL END
  WHERE id = p_timesheet_id
    AND business_id = v_timesheet.business_id;

  UPDATE public.approvals
  SET status = p_decision, updated_at = now()
  WHERE id = v_timesheet.approval_id
    AND business_id = v_timesheet.business_id;

  IF p_decision = 'rejected' THEN
    UPDATE public.timesheets
    SET status = 'reopened'
    WHERE id = p_timesheet_id
      AND business_id = v_timesheet.business_id;
  END IF;

  RETURN QUERY
  SELECT ts.id, ts.status
  FROM public.timesheets ts
  WHERE ts.id = p_timesheet_id;
END;
$function$;

-- Daily rollups and totals are maintenance/trigger operations, not user RPCs.
REVOKE ALL ON FUNCTION public.recompute_timesheet_totals(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.timesheet_recompute_on_entry_change() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.update_daily_summary(date) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.recompute_timesheet_totals(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.update_daily_summary(date) TO service_role;

REVOKE ALL ON FUNCTION public.get_active_time_entry() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_active_time_entry(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.start_time_tracking(uuid, text, uuid, uuid, text[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.stop_time_tracking(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.stop_time_tracking() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.add_manual_time_entry(uuid, text, timestamptz, timestamptz, boolean, text[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_time_entries_range(uuid, date, date) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.request_time_off(uuid, text, date, date, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.approve_time_off(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.deny_time_off(uuid, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.upsert_timesheet_draft(uuid, date, date) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.submit_timesheet(uuid, uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.decide_timesheet(uuid, text, uuid, text) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.get_active_time_entry() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_active_time_entry(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.start_time_tracking(uuid, text, uuid, uuid, text[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.stop_time_tracking(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.stop_time_tracking() TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_manual_time_entry(uuid, text, timestamptz, timestamptz, boolean, text[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_time_entries_range(uuid, date, date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.request_time_off(uuid, text, date, date, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_time_off(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.deny_time_off(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.upsert_timesheet_draft(uuid, date, date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_timesheet(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_timesheet(uuid, text, uuid, text) TO authenticated;
