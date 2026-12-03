-- Tenant guard for the reporting-structure writer.
--
-- DEFECT (confirmed by exploit on a replayed database)
--   public.set_reporting_manager is SECURITY DEFINER and had NO authorization
--   check. It derives business_id from p_staff_id and writes
--   reporting_structure. Because SECURITY DEFINER bypasses RLS, any caller --
--   including `anon` -- could pass a staff id belonging to ANOTHER tenant and
--   have a row written into that tenant's reporting structure.
--
--   Reproduced against the full chain:
--     SET ROLE authenticated;
--     SELECT set_config('request.jwt.claims',
--            json_build_object('sub', <tenant-A owner>)::text, false);
--     SELECT set_reporting_manager(<tenant-B staff id>, NULL, 'pwned', NULL);
--     -> succeeded; 1 row written into tenant B.
--
-- WHY THE EXISTING CLOSURE MISSED IT
--   zz_rpc_tenant_guards_closure.sql (and the generator behind it) covers
--   SECURITY DEFINER functions that take a `p_business_id` parameter. This
--   function takes `p_staff_id` and derives the business itself, so it was
--   never in scope. Any RPC of that shape is likewise uncovered -- the guard
--   belongs on the function, not only on the parameter name.
--
-- SECOND DEFECT (same class, data integrity rather than authorization)
--   p_manager_id was never checked against the business, so a reporting line
--   could point at a manager in a different tenant. That leaves
--   reporting_structure rows whose staff_id and manager_id belong to
--   different businesses, which any org-chart or manager-resolution query then
--   reads as a real relationship.
--
-- FIX
--   1. Resolve the business from the staff row, and fail if it does not exist.
--   2. Require owner/admin in that business for any caller with JWT claims.
--      Server-side contexts (triggers, pg_cron, service role) carry no `sub`
--      claim and stay authorized -- the same precedent as is_business_member().
--      A guard that also blocked those would break the legitimate internal
--      callers rather than fix the hole.
--   3. Require the manager to belong to the same business.
--   4. Revoke the blanket anon grant; this is not a pre-auth RPC.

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
BEGIN
  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Unknown staff member.';
  END IF;

  -- Browser sessions carry a `sub` claim and must be owner/admin here.
  IF (COALESCE(NULLIF(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub') IS NOT NULL THEN
    PERFORM 1
    FROM public.get_current_staff() gcs
    WHERE gcs.business_id = v_business_id
      AND gcs.role IN ('owner', 'admin');
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Reporting structure changes require owner/admin in this business.';
    END IF;
  END IF;

  -- A reporting line may never cross a tenant boundary.
  IF p_manager_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = p_manager_id AND s.business_id = v_business_id
    ) THEN
      RAISE EXCEPTION 'Manager must belong to the same business.';
    END IF;
  END IF;

  IF p_manager_id IS NULL THEN
    v_level := 0; -- Top level
  ELSE
    SELECT COALESCE(MAX(level), 0) + 1 INTO v_level
    FROM public.reporting_structure
    WHERE staff_id = p_manager_id;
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

-- Not a pre-auth RPC: the blanket grant from 998 must not reach it.
REVOKE ALL ON FUNCTION public.set_reporting_manager(UUID, UUID, TEXT, TEXT) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.set_reporting_manager(UUID, UUID, TEXT, TEXT) TO authenticated;

COMMENT ON FUNCTION public.set_reporting_manager(UUID, UUID, TEXT, TEXT) IS
  'Sets a staff member''s reporting line. Owner/admin required in the target business; the manager must belong to the same business.';
