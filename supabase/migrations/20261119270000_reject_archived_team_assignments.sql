-- Prevent new active memberships from being attached to archived teams
-- or departments. Lock parent rows in department -> team order so archive
-- operations and assignment writes serialize without reversing lock order.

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
  v_initial_team_department UUID;
  v_team_active BOOLEAN;
  v_department_business UUID;
  v_department_active BOOLEAN;
  v_position_business UUID;
  v_position_department UUID;
BEGIN
  SELECT s.business_id INTO v_staff_business
  FROM public.staff s
  WHERE s.id = NEW.staff_id
  FOR SHARE;

  IF v_staff_business IS NULL THEN
    RAISE EXCEPTION 'Staff member not found' USING ERRCODE = '23503';
  END IF;

  -- Read team metadata first so its parent department can be locked before
  -- the team row. The team is re-read and compared after both locks are held.
  IF NEW.team_id IS NOT NULL THEN
    SELECT t.business_id, t.department_id
      INTO v_team_business, v_initial_team_department
    FROM public.teams t
    WHERE t.id = NEW.team_id;

    IF v_team_business IS NULL OR v_team_business <> v_staff_business THEN
      RAISE EXCEPTION 'Team and staff member must belong to the same business'
        USING ERRCODE = '23514';
    END IF;

    IF v_initial_team_department IS NOT NULL THEN
      IF NEW.department_id IS NULL THEN
        NEW.department_id := v_initial_team_department;
      ELSIF NEW.department_id <> v_initial_team_department THEN
        RAISE EXCEPTION 'Team and assignment department do not match'
          USING ERRCODE = '23514';
      END IF;
    END IF;
  END IF;

  -- Parent first: archive_org_structure locks departments before their teams.
  IF NEW.department_id IS NOT NULL THEN
    SELECT d.business_id, d.is_active
      INTO v_department_business, v_department_active
    FROM public.departments d
    WHERE d.id = NEW.department_id
    FOR SHARE;

    IF v_department_business IS NULL OR v_department_business <> v_staff_business THEN
      RAISE EXCEPTION 'Department and staff member must belong to the same business'
        USING ERRCODE = '23514';
    END IF;

    IF COALESCE(NEW.is_active, TRUE) AND v_department_active IS DISTINCT FROM TRUE THEN
      RAISE EXCEPTION 'An active assignment cannot use an archived department'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  IF NEW.team_id IS NOT NULL THEN
    SELECT t.business_id, t.department_id, t.is_active
      INTO v_team_business, v_team_department, v_team_active
    FROM public.teams t
    WHERE t.id = NEW.team_id
    FOR SHARE;

    IF v_team_business IS NULL OR v_team_business <> v_staff_business THEN
      RAISE EXCEPTION 'Team and staff member must belong to the same business'
        USING ERRCODE = '23514';
    END IF;

    IF v_team_department IS DISTINCT FROM v_initial_team_department THEN
      RAISE EXCEPTION 'Team department changed during assignment; retry the operation'
        USING ERRCODE = '40001';
    END IF;

    IF COALESCE(NEW.is_active, TRUE) AND v_team_active IS DISTINCT FROM TRUE THEN
      RAISE EXCEPTION 'An active assignment cannot use an archived team'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  IF NEW.position_id IS NOT NULL THEN
    SELECT p.business_id, p.department_id
      INTO v_position_business, v_position_department
    FROM public.positions p
    WHERE p.id = NEW.position_id
    FOR SHARE;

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

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.enforce_staff_assignment_tenant() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_staff_assignment_tenant() TO service_role;

DO $verify$
DECLARE
  v_definition TEXT;
  v_definer BOOLEAN;
BEGIN
  SELECT p.prosecdef, pg_get_functiondef(p.oid)
    INTO v_definer, v_definition
  FROM pg_proc p
  WHERE p.oid = 'public.enforce_staff_assignment_tenant()'::regprocedure;

  IF v_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'staff assignment integrity guard must remain SECURITY DEFINER';
  END IF;
  IF position('FOR SHARE' IN upper(v_definition)) = 0
     OR position('ARCHIVED TEAM' IN upper(v_definition)) = 0
     OR position('ARCHIVED DEPARTMENT' IN upper(v_definition)) = 0 THEN
    RAISE EXCEPTION 'staff assignment guard does not lock and reject archived organization nodes';
  END IF;
END
$verify$;

COMMENT ON FUNCTION public.enforce_staff_assignment_tenant() IS
  'Enforces same-business staff/team/department/position links and rejects active assignments to archived teams or departments under parent-first row locks.';
