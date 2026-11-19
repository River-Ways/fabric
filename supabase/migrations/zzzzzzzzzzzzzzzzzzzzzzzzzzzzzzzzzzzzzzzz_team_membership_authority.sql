-- Team membership writes use the canonical staff_assignments table.
-- This RPC keeps the membership mutation atomic and tenant-scoped; clients
-- never receive direct write authority over staff_assignments.

BEGIN;

CREATE OR REPLACE FUNCTION public.replace_team_members(
  p_team_id uuid,
  p_staff_ids uuid[] DEFAULT '{}'::uuid[]
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
  v_department_id uuid;
  v_organization_id uuid;
  v_actor_authorized boolean;
  v_staff_id uuid;
  v_requested_ids uuid[];
  v_assignment_id uuid;
  v_active_count integer;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING errcode = '42501';
  END IF;

  SELECT t.business_id, t.department_id, b.organization_id
    INTO v_business_id, v_department_id, v_organization_id
  FROM public.teams t
  JOIN public.businesses b ON b.id = t.business_id
  WHERE t.id = p_team_id
    AND COALESCE(t.is_active, true)
  FOR UPDATE OF t;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Team not found' USING errcode = 'P0002';
  END IF;

  SELECT
    EXISTS (
      SELECT 1
      FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = v_business_id
        AND COALESCE(s.active, true)
        AND COALESCE(s.is_active, true)
        AND s.role IN ('owner', 'admin')
    )
    OR EXISTS (
      SELECT 1
      FROM public.organization_memberships om
      WHERE om.organization_id = v_organization_id
        AND om.user_id = auth.uid()
        AND om.is_active IS TRUE
        AND om.role IN ('group_owner', 'group_admin')
    )
  INTO v_actor_authorized;

  IF NOT v_actor_authorized THEN
    RAISE EXCEPTION 'Team membership administration is not authorized' USING errcode = '42501';
  END IF;

  -- Normalize the request once: ignore NULLs and remove duplicates so
  -- SQL three-valued array comparisons cannot accidentally preserve removals.
  SELECT COALESCE(array_agg(DISTINCT requested.staff_id), '{}'::uuid[])
    INTO v_requested_ids
  FROM unnest(COALESCE(p_staff_ids, '{}'::uuid[])) AS requested(staff_id)
  WHERE requested.staff_id IS NOT NULL;

  -- Reject the entire request if any selected person is outside this business
  -- or is inactive. Never partially apply a cross-tenant selection.
  IF EXISTS (
    SELECT 1
    FROM unnest(v_requested_ids) AS requested(staff_id)
    LEFT JOIN public.staff s
      ON s.id = requested.staff_id
     AND s.business_id = v_business_id
     AND COALESCE(s.active, true)
     AND COALESCE(s.is_active, true)
    WHERE requested.staff_id IS NOT NULL
      AND s.id IS NULL
  ) THEN
    RAISE EXCEPTION 'Every team member must be active in the team business' USING errcode = '42501';
  END IF;

  -- Serialize edits to the same team so concurrent saves cannot interleave.
  PERFORM pg_advisory_xact_lock(hashtextextended('team-members:' || p_team_id::text, 0));

  UPDATE public.staff_assignments sa
     SET is_active = false,
         end_date = COALESCE(sa.end_date, CURRENT_DATE),
         ended_at = now(),
         updated_at = now()
   WHERE sa.business_id = v_business_id
     AND sa.team_id = p_team_id
     AND COALESCE(sa.is_active, true)
     AND sa.entity_type IS NULL
     AND sa.entity_id IS NULL
     AND NOT (sa.staff_id = ANY(v_requested_ids));

  FOR v_staff_id IN
    SELECT DISTINCT requested.staff_id
    FROM unnest(v_requested_ids) AS requested(staff_id)
  LOOP
    SELECT sa.id INTO v_assignment_id
    FROM public.staff_assignments sa
    WHERE sa.business_id = v_business_id
      AND sa.team_id = p_team_id
      AND sa.staff_id = v_staff_id
      AND sa.entity_type IS NULL
     AND sa.entity_id IS NULL
    ORDER BY COALESCE(sa.is_active, true) DESC, sa.created_at DESC
    LIMIT 1
    FOR UPDATE;

    IF v_assignment_id IS NULL THEN
      INSERT INTO public.staff_assignments (
        business_id, staff_id, department_id, team_id, assignment_type,
        role_in_dept, start_date, is_primary, is_active, assigned_at,
        created_at, updated_at
      ) VALUES (
        v_business_id, v_staff_id, v_department_id, p_team_id, 'primary',
        'member', CURRENT_DATE, false, true, now(), now(), now()
      );
    ELSE
      UPDATE public.staff_assignments
         SET business_id = v_business_id,
             department_id = v_department_id,
             assignment_type = 'primary',
             role_in_dept = 'member',
             start_date = COALESCE(start_date, CURRENT_DATE),
             end_date = NULL,
             ended_at = NULL,
             is_active = true,
             assigned_at = now(),
             updated_at = now()
       WHERE id = v_assignment_id;
    END IF;
  END LOOP;

  SELECT count(*) INTO v_active_count
  FROM public.staff_assignments sa
  WHERE sa.business_id = v_business_id
    AND sa.team_id = p_team_id
    AND COALESCE(sa.is_active, true)
    AND sa.entity_type IS NULL
     AND sa.entity_id IS NULL;

  RETURN v_active_count;
END;
$function$;

-- Keep tenant relationships read-only to browser roles. Membership writes
-- must pass through the validated SECURITY DEFINER RPC above.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.staff_assignments FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.replace_team_members(uuid, uuid[]) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.replace_team_members(uuid, uuid[]) TO authenticated;

COMMIT;
