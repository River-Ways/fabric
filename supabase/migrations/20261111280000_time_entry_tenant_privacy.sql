-- Close the legacy time-entry tenant boundary and make timer writes business-explicit.
-- Older policies in 018, 031 and 998 were permissive OR policies: a single broad
-- business policy defeated the claimant-only policy. Client writes now use guarded RPCs.

DROP POLICY IF EXISTS "Time entries view own" ON public.time_entries;
DROP POLICY IF EXISTS "Time entries view business" ON public.time_entries;
DROP POLICY IF EXISTS "Time entries manage" ON public.time_entries;
DROP POLICY IF EXISTS "Staff can access time entries" ON public.time_entries;
DROP POLICY IF EXISTS "Business members can view time entries" ON public.time_entries;
DROP POLICY IF EXISTS "Business members can insert time entries" ON public.time_entries;
DROP POLICY IF EXISTS "Business members can update time entries" ON public.time_entries;
DROP POLICY IF EXISTS "Business members can delete time entries" ON public.time_entries;

CREATE OR REPLACE FUNCTION public.can_view_business_time_entries(p_business_id UUID)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.staff manager
    WHERE manager.business_id = p_business_id
      AND manager.user_id = auth.uid()
      AND manager.role IN ('owner', 'admin', 'manager')
      AND COALESCE(manager.active, TRUE) = TRUE
      AND COALESCE(manager.is_active, TRUE) = TRUE
  );
$$;
REVOKE ALL ON FUNCTION public.can_view_business_time_entries(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_view_business_time_entries(UUID) TO authenticated;

CREATE POLICY time_entries_select_own_or_authorized_manager
  ON public.time_entries FOR SELECT
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff claimant
      WHERE claimant.id = time_entries.staff_id
        AND claimant.user_id = auth.uid()
        AND COALESCE(claimant.active, TRUE) = TRUE
        AND COALESCE(claimant.is_active, TRUE) = TRUE
    )
    OR public.can_view_business_time_entries(time_entries.business_id)
  );

-- All supported client writes go through the caller/business-guarded functions below.
REVOKE INSERT, UPDATE, DELETE ON public.time_entries FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.time_entries TO authenticated;

-- Retire legacy time-off RPCs that selected staff by auth.uid() alone.
-- All new signatures require the explicit business selected in the workspace.
DROP FUNCTION IF EXISTS public.request_time_off(TEXT, DATE, DATE, TEXT);
DROP FUNCTION IF EXISTS public.approve_time_off(UUID);
DROP FUNCTION IF EXISTS public.deny_time_off(UUID, TEXT);

CREATE OR REPLACE FUNCTION public.request_time_off(
  p_leave_type TEXT,
  p_start_date DATE,
  p_end_date DATE,
  p_reason TEXT,
  p_business_id UUID
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_staff_id UUID;
  v_request_id UUID;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL THEN
    RAISE EXCEPTION 'An authenticated workspace employee is required.' USING ERRCODE = '42501';
  END IF;
  SELECT s.id INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  ORDER BY s.id
  LIMIT 1;
  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Active membership in the selected business is required.' USING ERRCODE = '42501';
  END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date < p_start_date
     OR p_end_date - p_start_date > 365
     OR NULLIF(BTRIM(p_leave_type), '') IS NULL
     OR length(COALESCE(p_reason, '')) > 2000 THEN
    RAISE EXCEPTION 'Invalid time-off request details.' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.time_off_requests (
    business_id, staff_id, leave_type, start_date, end_date, total_days, reason
  ) VALUES (
    p_business_id, v_staff_id, p_leave_type, p_start_date, p_end_date,
    p_end_date - p_start_date + 1, NULLIF(BTRIM(COALESCE(p_reason, '')), '')
  ) RETURNING id INTO v_request_id;
  RETURN v_request_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.approve_time_off(
  p_request_id UUID,
  p_business_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.' USING ERRCODE = '42501';
  END IF;
  SELECT s.id, s.role INTO v_actor_id, v_actor_role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  ORDER BY s.id
  LIMIT 1;
  IF v_actor_id IS NULL OR COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an active workspace manager can approve time off.' USING ERRCODE = '42501';
  END IF;
  UPDATE public.time_off_requests
  SET status = 'approved', approved_by = v_actor_id, approved_at = NOW()
  WHERE id = p_request_id AND business_id = p_business_id
    AND staff_id IS DISTINCT FROM v_actor_id AND status = 'pending';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending time-off request not found in this workspace.';
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.deny_time_off(
  p_request_id UUID,
  p_reason TEXT,
  p_business_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_actor_id UUID;
  v_actor_role TEXT;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required.' USING ERRCODE = '42501';
  END IF;
  SELECT s.id, s.role INTO v_actor_id, v_actor_role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  ORDER BY s.id
  LIMIT 1;
  IF v_actor_id IS NULL OR COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an active workspace manager can deny time off.' USING ERRCODE = '42501';
  END IF;
  IF length(BTRIM(COALESCE(p_reason, ''))) NOT BETWEEN 8 AND 1000 THEN
    RAISE EXCEPTION 'A rejection reason must contain 8 to 1000 characters.' USING ERRCODE = '22023';
  END IF;
  UPDATE public.time_off_requests
  SET status = 'denied', denial_reason = BTRIM(p_reason)
  WHERE id = p_request_id AND business_id = p_business_id
    AND staff_id IS DISTINCT FROM v_actor_id AND status = 'pending';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending time-off request not found in this workspace.';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.request_time_off(TEXT, DATE, DATE, TEXT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.approve_time_off(UUID, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.deny_time_off(UUID, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_time_off(TEXT, DATE, DATE, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_time_off(UUID, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.deny_time_off(UUID, TEXT, UUID) TO authenticated;

-- Replace ambiguous legacy signatures. Business is explicit so multi-business
-- users cannot accidentally create or stop a timer in an arbitrary workspace.
DROP FUNCTION IF EXISTS public.start_time_tracking(TEXT, UUID, UUID, TEXT[]);
DROP FUNCTION IF EXISTS public.start_time_tracking(TEXT, UUID, UUID, TEXT[], UUID);
DROP FUNCTION IF EXISTS public.stop_time_tracking();
DROP FUNCTION IF EXISTS public.add_manual_time_entry(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT[]);
-- The workspace-scope migration on the redesign base introduced the same
-- named parameters with business_id last. Remove that overload before
-- installing this canonical business-first signature; PostgREST cannot safely
-- resolve two overloads that expose the same argument names in different order.
DROP FUNCTION IF EXISTS public.add_manual_time_entry(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT[], UUID);

CREATE OR REPLACE FUNCTION public.start_time_tracking(
  p_business_id UUID,
  p_description TEXT DEFAULT NULL,
  p_task_id UUID DEFAULT NULL,
  p_project_id UUID DEFAULT NULL,
  p_tags TEXT[] DEFAULT '{}'
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_entry_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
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
  IF p_business_id IS NULL
     OR length(btrim(COALESCE(p_description, ''))) > 2000
     OR COALESCE(cardinality(p_tags), 0) > 20
     OR EXISTS (SELECT 1 FROM unnest(COALESCE(p_tags, '{}'::TEXT[])) tag WHERE length(tag) > 64) THEN
    RAISE EXCEPTION 'Invalid time-entry details' USING ERRCODE = '22023';
  END IF;
  IF p_task_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.tasks t WHERE t.id = p_task_id AND t.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Task must belong to the selected business' USING ERRCODE = '42501';
  END IF;
  IF p_project_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.projects p WHERE p.id = p_project_id AND p.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Project must belong to the selected business' USING ERRCODE = '42501';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext(v_actor.id::TEXT), hashtext('time_entries_active'));
  UPDATE public.time_entries
  SET status = 'stopped', end_time = NOW()
  WHERE staff_id = v_actor.id
    AND business_id = p_business_id
    AND status = 'active';
  INSERT INTO public.time_entries (
    business_id, staff_id, task_id, project_id, description, tags, status
  ) VALUES (
    p_business_id, v_actor.id, p_task_id, p_project_id,
    NULLIF(btrim(p_description), ''), COALESCE(p_tags, '{}'::TEXT[]), 'active'
  ) RETURNING id INTO v_entry_id;
  RETURN v_entry_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.stop_time_tracking(p_business_id UUID)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_duration INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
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

  -- Serialize stop with start_time_tracking. Legacy data can contain more
  -- than one active row; UPDATE ... RETURNING INTO would raise on multiple rows.
  PERFORM pg_advisory_xact_lock(hashtext(v_actor.id::TEXT), hashtext('time_entries_active'));
  WITH stopped AS (
    UPDATE public.time_entries
       SET status = 'stopped', end_time = NOW()
     WHERE staff_id = v_actor.id
       AND business_id = p_business_id
       AND status = 'active'
    RETURNING GREATEST(0, EXTRACT(EPOCH FROM (end_time - start_time)) / 60)::INTEGER AS duration_minutes
  )
  SELECT COALESCE(MAX(duration_minutes), 0)
    INTO v_duration
    FROM stopped;

  RETURN v_duration;
END;
$$;

CREATE OR REPLACE FUNCTION public.add_manual_time_entry(
  p_business_id UUID,
  p_description TEXT,
  p_start_time TIMESTAMPTZ,
  p_end_time TIMESTAMPTZ,
  p_billable BOOLEAN DEFAULT TRUE,
  p_tags TEXT[] DEFAULT '{}'
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_entry_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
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
  IF p_start_time IS NULL OR p_end_time IS NULL OR p_end_time <= p_start_time
     OR p_end_time - p_start_time > INTERVAL '24 hours'
     OR p_end_time > NOW() + INTERVAL '5 minutes'
     OR length(btrim(COALESCE(p_description, ''))) > 2000
     OR COALESCE(cardinality(p_tags), 0) > 20
     OR EXISTS (SELECT 1 FROM unnest(COALESCE(p_tags, '{}'::TEXT[])) tag WHERE length(tag) > 64) THEN
    RAISE EXCEPTION 'Invalid manual time-entry details or time range' USING ERRCODE = '22023';
  END IF;
  INSERT INTO public.time_entries (
    business_id, staff_id, description, start_time, end_time,
    is_manual, billable, tags, status
  ) VALUES (
    p_business_id, v_actor.id, NULLIF(btrim(p_description), ''),
    p_start_time, p_end_time, TRUE, COALESCE(p_billable, TRUE),
    COALESCE(p_tags, '{}'::TEXT[]), 'stopped'
  ) RETURNING id INTO v_entry_id;
  RETURN v_entry_id;
END;
$$;

REVOKE ALL ON FUNCTION public.start_time_tracking(UUID, TEXT, UUID, UUID, TEXT[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.stop_time_tracking(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.add_manual_time_entry(UUID, TEXT, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_time_tracking(UUID, TEXT, UUID, UUID, TEXT[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.stop_time_tracking(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_manual_time_entry(UUID, TEXT, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT[]) TO authenticated;


-- Harden the legacy read RPCs too: they remain callable by authenticated clients,
-- but return only the caller's active staff records and have a fixed search_path.
CREATE OR REPLACE FUNCTION public.get_active_time_entry()
RETURNS public.time_entries
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_entry public.time_entries%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT te.* INTO v_entry
  FROM public.time_entries te
  JOIN public.staff s ON s.id = te.staff_id
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
    AND te.status = 'active'
  ORDER BY te.start_time DESC
  LIMIT 1;
  RETURN v_entry;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_time_entries_range(
  p_start_date DATE,
  p_end_date DATE
)
RETURNS TABLE (
  id UUID,
  description TEXT,
  start_time TIMESTAMPTZ,
  end_time TIMESTAMPTZ,
  duration_minutes INTEGER,
  billable BOOLEAN,
  tags TEXT[],
  task_title TEXT,
  project_name TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL
     OR p_end_date < p_start_date
     OR p_end_date - p_start_date > 92 THEN
    RAISE EXCEPTION 'Choose a valid date range of 93 days or fewer' USING ERRCODE = '22023';
  END IF;
  RETURN QUERY
  SELECT
    te.id, te.description, te.start_time, te.end_time,
    te.duration_minutes::INTEGER, te.billable, te.tags,
    t.title, p.name
  FROM public.time_entries te
  JOIN public.staff s ON s.id = te.staff_id
  LEFT JOIN public.tasks t ON t.id = te.task_id
  LEFT JOIN public.projects p ON p.id = te.project_id
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
    AND te.start_time >= p_start_date::TIMESTAMP
    AND te.start_time < (p_end_date + 1)::TIMESTAMP
    AND te.status = 'stopped'
  ORDER BY te.start_time DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.get_active_time_entry() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_time_entries_range(DATE, DATE) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_active_time_entry() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_time_entries_range(DATE, DATE) TO authenticated;
