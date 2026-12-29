-- Harden legacy RLS predicates against temporary-schema shadowing.
--
-- These SECURITY DEFINER helpers are used by row-level policies throughout
-- the operations modules. An unset function search_path allows a caller's
-- temporary schema to shadow the unqualified "staff" relation. Pin the path
-- and schema-qualify every referenced relation/function while preserving the
-- existing owner/admin semantics.

BEGIN;

CREATE OR REPLACE FUNCTION public.user_in_business(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
  SELECT EXISTS (
    SELECT 1
      FROM public.staff AS s
     WHERE s.user_id = (SELECT auth.uid())
       AND s.business_id = p_business_id
  );
$function$;

COMMENT ON FUNCTION public.user_in_business(uuid) IS
  'RLS predicate: true only for a staff member of the supplied business. SECURITY DEFINER uses a pinned search_path and schema-qualified staff relation to prevent temporary-schema shadowing.';

CREATE OR REPLACE FUNCTION public.user_is_admin(p_business_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
  SELECT EXISTS (
    SELECT 1
      FROM public.staff AS s
     WHERE s.user_id = (SELECT auth.uid())
       AND s.business_id = p_business_id
       AND s.role IN ('owner', 'admin')
  );
$function$;

COMMENT ON FUNCTION public.user_is_admin(uuid) IS
  'RLS predicate: true only for an owner/admin staff member of the supplied business. SECURITY DEFINER uses a pinned search_path and schema-qualified staff relation to prevent temporary-schema shadowing.';

DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM pg_proc AS p
     WHERE p.oid = 'public.user_in_business(uuid)'::regprocedure
       AND p.prosecdef
       AND p.proconfig @> ARRAY['search_path=pg_catalog, public, auth, pg_temp']
       AND pg_get_functiondef(p.oid) LIKE '%FROM public.staff%'
  ) THEN
    RAISE EXCEPTION 'user_in_business is not hardened against search_path shadowing';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM pg_proc AS p
     WHERE p.oid = 'public.user_is_admin(uuid)'::regprocedure
       AND p.prosecdef
       AND p.proconfig @> ARRAY['search_path=pg_catalog, public, auth, pg_temp']
       AND pg_get_functiondef(p.oid) LIKE '%FROM public.staff%'
  ) THEN
    RAISE EXCEPTION 'user_is_admin is not hardened against search_path shadowing';
  END IF;
END;
$verify$;

COMMIT;
