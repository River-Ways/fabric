-- Return every active business membership for the supplied identity.
-- The caller-facing wrappers below scope the result to p_business_id. A LIMIT 1
-- here silently denied legitimate multi-business users depending on row order.
-- This resolver remains inaccessible to authenticated callers; only the
-- SECURITY DEFINER can_export_* wrappers may use it.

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
  v_result text;
BEGIN
  SELECT pg_get_function_result('public.export_authority_for_user(uuid)'::regprocedure)
    INTO v_result;
  IF v_result NOT ILIKE '%business_id uuid%'
     OR v_result NOT ILIKE '%can_export_business boolean%'
     OR v_result NOT ILIKE '%can_export_scoped boolean%' THEN
    RAISE EXCEPTION 'export authority resolver return contract changed: %', v_result;
  END IF;
  IF has_function_privilege('authenticated', 'public.export_authority_for_user(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated can directly call the raw export authority resolver';
  END IF;
END
$verify$;
