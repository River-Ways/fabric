-- Prevent cycles in the canonical reporting_structure hierarchy.
-- set_reporting_manager already enforces tenant membership and owner/admin
-- authority. This adds the missing graph-integrity invariant: a person cannot
-- report to themselves or to one of their own descendants.

CREATE OR REPLACE FUNCTION public.set_reporting_manager(
  p_staff_id UUID,
  p_manager_id UUID,
  p_position_title TEXT,
  p_department TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_level INTEGER;
  v_business_id UUID;
  v_cycle BOOLEAN := FALSE;
BEGIN
  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Unknown staff member.';
  END IF;

  IF (COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub') IS NOT NULL THEN
    PERFORM 1
    FROM public.get_current_staff() gcs
    WHERE gcs.business_id = v_business_id
      AND gcs.role IN ('owner', 'admin');
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Reporting structure changes require owner/admin in this business.';
    END IF;
  END IF;

  IF p_manager_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = p_manager_id AND s.business_id = v_business_id
    ) THEN
      RAISE EXCEPTION 'Manager must belong to the same business.';
    END IF;

    IF p_manager_id = p_staff_id THEN
      RAISE EXCEPTION 'A staff member cannot report to themselves.';
    END IF;

    -- Walk upward from the proposed manager. If the target staff member is
    -- already in that chain, assigning this manager would create a cycle.
    WITH RECURSIVE manager_chain(staff_id, manager_id) AS (
      SELECT rs.staff_id, rs.manager_id
      FROM public.reporting_structure rs
      WHERE rs.business_id = v_business_id
        AND rs.staff_id = p_manager_id
      UNION
      SELECT parent.staff_id, parent.manager_id
      FROM public.reporting_structure parent
      JOIN manager_chain child ON child.manager_id = parent.staff_id
      WHERE parent.business_id = v_business_id
    )
    SELECT EXISTS (
      SELECT 1 FROM manager_chain WHERE staff_id = p_staff_id
    ) INTO v_cycle;

    IF v_cycle THEN
      RAISE EXCEPTION 'Reporting line would create a hierarchy cycle.';
    END IF;
  END IF;

  IF p_manager_id IS NULL THEN
    v_level := 0;
  ELSE
    SELECT COALESCE(MAX(level), 0) + 1 INTO v_level
    FROM public.reporting_structure
    WHERE staff_id = p_manager_id
      AND business_id = v_business_id;
  END IF;

  INSERT INTO public.reporting_structure (business_id, staff_id, manager_id, position_title, department, level)
  VALUES (v_business_id, p_staff_id, p_manager_id, p_position_title, p_department, v_level)
  ON CONFLICT (business_id, staff_id) DO UPDATE SET
    manager_id = p_manager_id,
    position_title = p_position_title,
    department = p_department,
    level = v_level,
    updated_at = NOW();
END;
$fn$;

REVOKE ALL ON FUNCTION public.set_reporting_manager(UUID, UUID, TEXT, TEXT) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_reporting_manager(UUID, UUID, TEXT, TEXT) TO authenticated;

COMMENT ON FUNCTION public.set_reporting_manager(UUID, UUID, TEXT, TEXT) IS
  'Sets a same-business reporting line. Owner/admin required for browser calls; rejects self-reporting and hierarchy cycles.';
