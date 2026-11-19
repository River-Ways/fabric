-- Team membership is represented by the existing canonical staff_assignments
-- table. Do not add a parallel team_members table.

-- Business members can discover team membership inside their own tenant.
DROP POLICY IF EXISTS "Business staff can view own assignments" ON public.staff_assignments;
DROP POLICY IF EXISTS staff_assignments_business_read ON public.staff_assignments;
CREATE POLICY staff_assignments_business_read
  ON public.staff_assignments
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff s
      WHERE s.id = staff_assignments.staff_id
        AND s.business_id IN (SELECT business_id FROM public.get_current_staff())
    )
  );

-- A staff assignment must never connect people, departments, teams or positions
-- across businesses. The trigger also derives the department from the team when
-- the caller omits it, keeping the relationship internally consistent.
CREATE OR REPLACE FUNCTION public.enforce_staff_assignment_tenant()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_staff_business UUID;
  v_team_business UUID;
  v_team_department UUID;
  v_department_business UUID;
  v_position_business UUID;
  v_position_department UUID;
BEGIN
  SELECT s.business_id INTO v_staff_business
  FROM public.staff s
  WHERE s.id = NEW.staff_id;

  IF v_staff_business IS NULL THEN
    RAISE EXCEPTION 'Staff member not found' USING ERRCODE = '23503';
  END IF;

  IF NEW.team_id IS NOT NULL THEN
    SELECT t.business_id, t.department_id
      INTO v_team_business, v_team_department
    FROM public.teams t
    WHERE t.id = NEW.team_id;

    IF v_team_business IS NULL OR v_team_business <> v_staff_business THEN
      RAISE EXCEPTION 'Team and staff member must belong to the same business'
        USING ERRCODE = '23514';
    END IF;

    IF v_team_department IS NOT NULL THEN
      IF NEW.department_id IS NULL THEN
        NEW.department_id := v_team_department;
      ELSIF NEW.department_id <> v_team_department THEN
        RAISE EXCEPTION 'Team and assignment department do not match'
          USING ERRCODE = '23514';
      END IF;
    END IF;
  END IF;

  IF NEW.position_id IS NOT NULL THEN
    SELECT p.business_id, p.department_id
      INTO v_position_business, v_position_department
    FROM public.positions p
    WHERE p.id = NEW.position_id;

    IF v_position_business IS NULL OR v_position_business <> v_staff_business THEN
      RAISE EXCEPTION 'Position and staff member must belong to the same business'
        USING ERRCODE = '23514';
    END IF;

    IF v_position_department IS NOT NULL
       AND NEW.department_id IS NOT NULL
       AND v_position_department <> NEW.department_id THEN
      RAISE EXCEPTION 'Position and assignment department do not match'
        USING ERRCODE = '23514';
    END IF;

    IF NEW.department_id IS NULL THEN
      NEW.department_id := v_position_department;
    END IF;
  END IF;

  IF NEW.department_id IS NOT NULL THEN
    SELECT d.business_id INTO v_department_business
    FROM public.departments d
    WHERE d.id = NEW.department_id;

    IF v_department_business IS NULL OR v_department_business <> v_staff_business THEN
      RAISE EXCEPTION 'Department and staff member must belong to the same business'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS enforce_staff_assignment_tenant_trg ON public.staff_assignments;
CREATE TRIGGER enforce_staff_assignment_tenant_trg
  BEFORE INSERT OR UPDATE OF staff_id, department_id, team_id, position_id
  ON public.staff_assignments
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_staff_assignment_tenant();

CREATE INDEX IF NOT EXISTS idx_staff_assignments_active_team
  ON public.staff_assignments (team_id, staff_id)
  WHERE is_active = TRUE AND team_id IS NOT NULL;

REVOKE ALL ON FUNCTION public.enforce_staff_assignment_tenant() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_staff_assignment_tenant() TO service_role;

DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'staff_assignments'
      AND policyname = 'staff_assignments_business_read'
      AND cmd = 'SELECT'
  ) THEN
    RAISE EXCEPTION 'Team membership read policy was not installed';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.staff_assignments'::regclass
      AND tgname = 'enforce_staff_assignment_tenant_trg'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Team membership tenant-integrity trigger was not installed';
  END IF;
END;
$verify$;
