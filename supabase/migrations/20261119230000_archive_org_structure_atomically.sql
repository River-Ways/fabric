-- Archive a team or department and end its active assignments in one transaction.
-- The caller's staff identity and tenant are resolved on the server.
CREATE OR REPLACE FUNCTION public.archive_org_structure(
  p_kind text,
  p_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_staff record;
  v_team_id uuid;
BEGIN
  SELECT * INTO v_staff
  FROM public.get_current_staff()
  LIMIT 1;

  IF v_staff.id IS NULL
     OR v_staff.business_id IS NULL
     OR COALESCE(v_staff.role, '') NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'Only business owners and admins can archive organization structure'
      USING ERRCODE = '42501';
  END IF;

  IF p_kind = 'team' THEN
    SELECT t.id INTO v_team_id
    FROM public.teams t
    WHERE t.id = p_id
      AND t.business_id = v_staff.business_id
    FOR UPDATE;

    IF v_team_id IS NULL THEN
      RAISE EXCEPTION 'Team not found in the current business'
        USING ERRCODE = '42501';
    END IF;

    UPDATE public.staff_assignments
    SET is_active = false,
        end_date = COALESCE(end_date, CURRENT_DATE),
        ended_at = COALESCE(ended_at, now()),
        updated_at = now()
    WHERE team_id = v_team_id
      AND business_id = v_staff.business_id
      AND is_active = true;

    UPDATE public.teams
    SET is_active = false
    WHERE id = v_team_id
      AND business_id = v_staff.business_id;

    RETURN jsonb_build_object('ok', true, 'kind', 'team', 'id', v_team_id);
  ELSIF p_kind = 'department' THEN
    PERFORM 1
    FROM public.departments d
    WHERE d.id = p_id
      AND d.business_id = v_staff.business_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Department not found in the current business'
        USING ERRCODE = '42501';
    END IF;

    UPDATE public.staff_assignments sa
    SET is_active = false,
        end_date = COALESCE(sa.end_date, CURRENT_DATE),
        ended_at = COALESCE(sa.ended_at, now()),
        updated_at = now()
    WHERE sa.business_id = v_staff.business_id
      AND sa.is_active = true
      AND (
        sa.department_id = p_id
        OR sa.team_id IN (
          SELECT t.id
          FROM public.teams t
          WHERE t.department_id = p_id
            AND t.business_id = v_staff.business_id
        )
      );

    UPDATE public.teams
    SET is_active = false
    WHERE department_id = p_id
      AND business_id = v_staff.business_id
      AND is_active = true;

    UPDATE public.departments
    SET is_active = false
    WHERE id = p_id
      AND business_id = v_staff.business_id;

    RETURN jsonb_build_object('ok', true, 'kind', 'department', 'id', p_id);
  ELSE
    RAISE EXCEPTION 'Unsupported organization structure type'
      USING ERRCODE = '22023';
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION public.archive_org_structure(text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.archive_org_structure(text, uuid) TO authenticated;
