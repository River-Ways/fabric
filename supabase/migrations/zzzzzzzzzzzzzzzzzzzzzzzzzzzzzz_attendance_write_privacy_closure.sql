-- Attendance clocking is an auditable state transition. Legacy self-service
-- and administrator FOR ALL policies allowed direct time edits that bypassed
-- clock_in_staff/clock_out_staff and attendance_events.

DROP POLICY IF EXISTS "Staff access own attendance" ON public.attendance_records;
DROP POLICY IF EXISTS "Admins can manage all attendance" ON public.attendance_records;
DROP POLICY IF EXISTS attendance_records_select ON public.attendance_records;
DROP POLICY IF EXISTS attendance_events_select ON public.attendance_events;

CREATE OR REPLACE FUNCTION public.can_read_attendance_for_staff(
  p_business_id UUID,
  p_staff_id UUID
)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.staff subject
    WHERE subject.id = p_staff_id
      AND subject.business_id = p_business_id
      AND (
        subject.user_id = auth.uid()
        OR EXISTS (
          SELECT 1
          FROM public.staff manager
          WHERE manager.business_id = p_business_id
            AND manager.user_id = auth.uid()
            AND manager.role IN ('owner', 'admin', 'manager', 'team_lead')
            AND COALESCE(manager.active, TRUE) = TRUE
            AND COALESCE(manager.is_active, TRUE) = TRUE
        )
      )
  );
$$;

REVOKE ALL ON FUNCTION public.can_read_attendance_for_staff(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_read_attendance_for_staff(UUID, UUID) TO authenticated;

CREATE POLICY attendance_records_select_self_or_authorized_manager
  ON public.attendance_records FOR SELECT
  USING (public.can_read_attendance_for_staff(business_id, staff_id));

CREATE POLICY attendance_events_select_self_or_authorized_manager
  ON public.attendance_events FOR SELECT
  USING (public.can_read_attendance_for_staff(business_id, staff_id));

REVOKE INSERT, UPDATE, DELETE ON public.attendance_records FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.attendance_events FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.attendance_records TO authenticated;
GRANT SELECT ON public.attendance_events TO authenticated;

-- Prevent trusted writers from associating an attendance row with another
-- business's staff member, including legacy compatibility writes.
CREATE OR REPLACE FUNCTION public.enforce_attendance_record_tenant()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_staff_business UUID;
BEGIN
  SELECT s.business_id INTO v_staff_business
  FROM public.staff s
  WHERE s.id = NEW.staff_id;
  IF v_staff_business IS NULL THEN
    RAISE EXCEPTION 'Attendance staff member does not exist' USING ERRCODE = '23503';
  END IF;
  IF NEW.business_id IS NULL THEN
    NEW.business_id := v_staff_business;
  ELSIF NEW.business_id <> v_staff_business THEN
    RAISE EXCEPTION 'Attendance record staff member must belong to the same business'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.enforce_attendance_record_tenant() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_enforce_attendance_record_tenant ON public.attendance_records;
CREATE TRIGGER trg_enforce_attendance_record_tenant
  BEFORE INSERT OR UPDATE OF business_id, staff_id ON public.attendance_records
  FOR EACH ROW EXECUTE FUNCTION public.enforce_attendance_record_tenant();

CREATE OR REPLACE FUNCTION public.enforce_attendance_event_tenant()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = NEW.staff_id
      AND s.business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Attendance event staff member must belong to the same business'
      USING ERRCODE = '23514';
  END IF;
  IF NEW.attendance_record_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.attendance_records r
    WHERE r.id = NEW.attendance_record_id
      AND r.business_id = NEW.business_id
      AND r.staff_id = NEW.staff_id
  ) THEN
    RAISE EXCEPTION 'Attendance event must reference the same staff member and business'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.enforce_attendance_event_tenant() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_enforce_attendance_event_tenant ON public.attendance_events;
CREATE TRIGGER trg_enforce_attendance_event_tenant
  BEFORE INSERT OR UPDATE OF business_id, staff_id, attendance_record_id ON public.attendance_events
  FOR EACH ROW EXECUTE FUNCTION public.enforce_attendance_event_tenant();
