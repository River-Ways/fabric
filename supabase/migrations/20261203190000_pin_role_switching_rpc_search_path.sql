-- Pin the search_path on the multi-role SECURITY DEFINER RPCs.
-- These functions read/write public staff tables and must not resolve objects
-- through a caller-controlled schema.
ALTER FUNCTION public.get_staff_roles(uuid)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.set_active_role(uuid, text)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.clear_active_role(uuid)
  SET search_path = pg_catalog, public, pg_temp;

DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = to_regprocedure('public.get_staff_roles(uuid)')
      AND p.prosecdef
      AND p.proconfig @> ARRAY['search_path=pg_catalog, public, pg_temp']
  ) THEN
    RAISE EXCEPTION 'get_staff_roles(uuid) did not retain the pinned SECURITY DEFINER search_path';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = to_regprocedure('public.set_active_role(uuid,text)')
      AND p.prosecdef
      AND p.proconfig @> ARRAY['search_path=pg_catalog, public, pg_temp']
  ) THEN
    RAISE EXCEPTION 'set_active_role(uuid,text) did not retain the pinned SECURITY DEFINER search_path';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = to_regprocedure('public.clear_active_role(uuid)')
      AND p.prosecdef
      AND p.proconfig @> ARRAY['search_path=pg_catalog, public, pg_temp']
  ) THEN
    RAISE EXCEPTION 'clear_active_role(uuid) did not retain the pinned SECURITY DEFINER search_path';
  END IF;
END
$verify$;
