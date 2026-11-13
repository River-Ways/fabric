-- Return every active membership for the requested identity.
-- The previous LIMIT 1 discarded all but an arbitrary membership before
-- callers could scope the result to the requested business. This caused
-- multi-business users to receive nondeterministic export authorization.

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
  ORDER BY s.business_id, s.id;
$function$;

REVOKE ALL ON FUNCTION public.export_authority_for_user(uuid)
  FROM PUBLIC, anon, authenticated;
