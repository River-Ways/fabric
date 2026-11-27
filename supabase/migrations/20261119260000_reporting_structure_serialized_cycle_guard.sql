-- Serialize reporting-line changes per business.
-- Without a transaction-scoped lock, two concurrent valid-looking moves can
-- each pass the recursive check and commit a cycle together.

CREATE OR REPLACE FUNCTION public.set_reporting_manager(
  p_staff_id UUID,
  p_manager_id UUID,
  p_position_title TEXT,
  p_department TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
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

  -- Every reporting-line mutation in this business takes the same lock.
  -- The lock lasts until transaction end, so a second RPC cannot evaluate
  -- its cycle check against a hierarchy that is concurrently being changed.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_business_id::text, 0));

  -- Revalidate and hold the target row stable after waiting for the lock.
  PERFORM 1
  FROM public.staff s
  WHERE s.id = p_staff_id AND s.business_id = v_business_id
  FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Staff member changed business or no longer exists.';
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
    PERFORM 1
    FROM public.staff s
    WHERE s.id = p_manager_id AND s.business_id = v_business_id
    FOR SHARE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Manager must belong to the same business.';
    END IF;

    IF p_manager_id = p_staff_id THEN
      RAISE EXCEPTION 'A staff member cannot report to themselves.';
    END IF;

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

DO $verify$
DECLARE
  v_definer BOOLEAN;
  v_config TEXT[];
  v_definition TEXT;
  v_lock_pos INTEGER;
  v_cycle_pos INTEGER;
BEGIN
  SELECT prosecdef, proconfig, pg_get_functiondef(oid)
    INTO v_definer, v_config, v_definition
  FROM pg_proc
  WHERE oid = 'public.set_reporting_manager(uuid,uuid,text,text)'::regprocedure;

  IF v_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'set_reporting_manager must remain SECURITY DEFINER';
  END IF;
  IF NOT ('search_path=pg_catalog, public, pg_temp' = ANY(COALESCE(v_config, ARRAY[]::text[]))) THEN
    RAISE EXCEPTION 'set_reporting_manager search_path is not pinned';
  END IF;

  v_lock_pos := position('PG_ADVISORY_XACT_LOCK' IN upper(v_definition));
  v_cycle_pos := position('WITH RECURSIVE' IN upper(v_definition));
  IF v_lock_pos = 0 OR v_cycle_pos = 0 OR v_lock_pos > v_cycle_pos THEN
    RAISE EXCEPTION 'reporting-line mutation must serialize before cycle validation';
  END IF;
END
$verify$;

COMMENT ON FUNCTION public.set_reporting_manager(UUID, UUID, TEXT, TEXT) IS
  'Sets a same-business reporting line. Owner/admin required for browser calls; serializes per-business updates and rejects self-reporting and hierarchy cycles.';
