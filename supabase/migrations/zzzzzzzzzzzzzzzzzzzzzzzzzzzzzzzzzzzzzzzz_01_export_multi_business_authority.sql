-- Preserve per-business export authority for users with multiple memberships.
--
-- The original export_authority_for_user(uuid) resolver used LIMIT 1 without
-- ORDER BY. Its callers then filtered the returned row by business_id. For a
-- user with two direct memberships, only one business could ever be authorized,
-- and which one depended on the physical/query plan row order.
--
-- Keep the original migration immutable. This additive replacement returns
-- every active direct membership in stable order; the wrappers continue to
-- select authority for the explicitly requested business.
--
-- This does not grant group-level export authority. The existing role contract
-- remains owner/admin for full business exports and owner/admin/manager for
-- scoped exports, based on a direct active staff membership in that business.

CREATE OR REPLACE FUNCTION public.export_authority_for_user(p_user_id uuid)
RETURNS TABLE(
  business_id uuid,
  role text,
  can_export_business boolean,
  can_export_scoped boolean
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  SELECT s.business_id,
         s.role,
         s.role = ANY (ARRAY['owner', 'admin']),
         s.role = ANY (ARRAY['owner', 'admin', 'manager'])
  FROM public.staff s
  WHERE s.user_id = p_user_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
    -- Duplicate active staff identities for the same business are ambiguous;
    -- do not let any one duplicate row confer export authority.
    AND 1 = (
      SELECT count(*)
      FROM public.staff duplicate_staff
      WHERE duplicate_staff.user_id = s.user_id
        AND duplicate_staff.business_id = s.business_id
        AND COALESCE(duplicate_staff.is_active, true)
        AND COALESCE(duplicate_staff.active, true)
    )
  ORDER BY s.business_id, s.id;
$function$;

REVOKE ALL ON FUNCTION public.export_authority_for_user(uuid) FROM PUBLIC, anon, authenticated;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef('public.export_authority_for_user(uuid)'::regprocedure)
    INTO v_definition;

  IF position('ORDER BY S.BUSINESS_ID, S.ID' IN upper(v_definition)) = 0 THEN
    RAISE EXCEPTION 'export_authority_for_user() must return all memberships in deterministic order';
  END IF;

  IF position('LIMIT 1' IN upper(v_definition)) > 0 THEN
    RAISE EXCEPTION 'export_authority_for_user() must not truncate multi-business memberships';
  END IF;

  IF position('SELECT COUNT(*)' IN upper(v_definition)) = 0 THEN
    RAISE EXCEPTION 'export_authority_for_user() must reject duplicate active staff identities';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.can_export_business_data(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.can_export_scoped_data(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated export wrappers lost their execute grants';
  END IF;
END
$verify$;
