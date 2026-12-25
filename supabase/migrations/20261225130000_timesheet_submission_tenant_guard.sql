-- Close the SECURITY DEFINER timesheet submission boundary.
-- The caller identity is derived from auth.uid(); p_submitter_id remains in
-- the signature only for compatibility with existing clients.
CREATE OR REPLACE FUNCTION public.submit_timesheet(
  p_timesheet_id UUID,
  p_submitter_id UUID
)
RETURNS TABLE(id UUID, status TEXT, approval_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $fn$
DECLARE
  v_staff RECORD;
  v_timesheet public.timesheets%ROWTYPE;
  v_approval_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT s.id, s.business_id, s.role
  INTO v_staff
  FROM public.get_current_staff() s
  LIMIT 1;

  IF v_staff.id IS NULL OR v_staff.business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF p_submitter_id IS NOT NULL AND p_submitter_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_timesheet
  FROM public.timesheets t
  WHERE t.id = p_timesheet_id
  FOR UPDATE;

  IF v_timesheet.id IS NULL
     OR v_timesheet.business_id IS DISTINCT FROM v_staff.business_id
     OR v_timesheet.staff_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_timesheet.status NOT IN ('draft', 'reopened') THEN
    RAISE EXCEPTION 'Timesheet is not in a submittable state' USING ERRCODE = '22023';
  END IF;

  -- Recompute only after ownership has been established.
  PERFORM public.recompute_timesheet_totals(p_timesheet_id);

  INSERT INTO public.approvals (
    business_id, entity_type, entity_id, requester_id,
    current_step, total_steps, status, description
  )
  VALUES (
    v_timesheet.business_id, 'timesheet', v_timesheet.id, v_staff.id,
    1, 1, 'pending',
    'Timesheet ' || v_timesheet.week_start || ' to ' || v_timesheet.week_end
  )
  RETURNING id INTO v_approval_id;

  UPDATE public.timesheets
  SET status = 'submitted',
      submitted_at = NOW(),
      approval_id = v_approval_id,
      updated_at = NOW()
  WHERE timesheets.id = p_timesheet_id
    AND timesheets.business_id = v_staff.business_id
    AND timesheets.staff_id = v_staff.id;

  UPDATE public.time_entries
  SET status = 'stopped'
  WHERE timesheet_id = p_timesheet_id
    AND business_id = v_staff.business_id
    AND staff_id = v_staff.id;

  RETURN QUERY
    SELECT t.id, t.status, t.approval_id
    FROM public.timesheets t
    WHERE t.id = p_timesheet_id
      AND t.business_id = v_staff.business_id
      AND t.staff_id = v_staff.id;
END;
$fn$;

REVOKE ALL ON FUNCTION public.submit_timesheet(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_timesheet(UUID, UUID) TO authenticated, service_role;

COMMENT ON FUNCTION public.submit_timesheet(UUID, UUID) IS
  'Submits only the authenticated caller''s own draft/reopened timesheet in their active business; p_submitter_id is compatibility-only and must match the caller.';

-- This overload accepts an arbitrary staff ID and is not used by the current
-- frontend. Keep it internal until a verified caller-specific authorization
-- contract exists; the no-argument, auth.uid()-bound overload remains available.
REVOKE ALL ON FUNCTION public.get_active_time_entry(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_active_time_entry(UUID) TO service_role;

-- Totals are maintained by the SECURITY DEFINER trigger and the guarded
-- submit RPC; direct client execution would permit arbitrary timesheet IDs.
REVOKE ALL ON FUNCTION public.recompute_timesheet_totals(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.recompute_timesheet_totals(UUID) TO service_role;
