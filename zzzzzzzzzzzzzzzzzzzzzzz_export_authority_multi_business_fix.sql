-- Multi-business export authority migration-order closure.
--
-- The earlier timestamped fix (20261225160000_export_authority_multi_business_fix.sql)
-- sorts BEFORE zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql.
-- That later closure recreates export_authority_for_user() with LIMIT 1, undoing
-- the multi-membership fix. This append-only migration sorts AFTER the existing
-- 22-z tenant closure, so the final resolver returns every active membership.
--
-- The caller-facing can_export_* wrappers continue to filter by the explicitly
-- requested business_id. The raw resolver remains unavailable to authenticated
-- callers. The two-business regression in tests/database/30_export_authorization.sql
-- is the executable proof for this behavior.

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
    AND COALESCE(s.active, true);
$function$;

REVOKE ALL ON FUNCTION public.export_authority_for_user(uuid) FROM PUBLIC, anon, authenticated;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef('public.export_authority_for_user(uuid)'::regprocedure)
    INTO v_definition;

  IF v_definition ILIKE '%LIMIT 1%' THEN
    RAISE EXCEPTION 'multi-business export authority regression: resolver still truncates memberships';
  END IF;

  IF has_function_privilege('authenticated', 'public.export_authority_for_user(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'multi-business export authority regression: authenticated can call raw resolver';
  END IF;

  IF to_regprocedure('public.can_export_business_data(uuid)') IS NULL
     OR to_regprocedure('public.can_export_scoped_data(uuid)') IS NULL THEN
    RAISE EXCEPTION 'multi-business export authority regression: caller-scoped wrappers are missing';
  END IF;
END
$verify$;
