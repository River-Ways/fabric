-- Make the shared membership resolvers fail closed on NULL and inactive flags.
CREATE OR REPLACE FUNCTION public.get_current_accessible_businesses()
RETURNS TABLE(business_id uuid, organization_id uuid, access_role text, access_reason text)
LANGUAGE sql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
  SELECT DISTINCT s.business_id,
         b.organization_id,
         s.role,
         'direct_membership'::text
  FROM public.staff s
  JOIN public.businesses b ON b.id = s.business_id
  WHERE s.user_id = auth.uid()
    AND s.is_active IS TRUE
    AND s.active IS TRUE

  UNION

  SELECT b.id,
         b.organization_id,
         om.role,
         'organization_scope'::text
  FROM public.organization_memberships om
  JOIN public.businesses b ON b.organization_id = om.organization_id
  WHERE om.user_id = auth.uid()
    AND om.is_active = true
    AND om.role IN ('group_owner','group_admin');
$function$

REVOKE ALL ON FUNCTION public.get_current_accessible_businesses() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_current_accessible_businesses() TO authenticated;

CREATE OR REPLACE FUNCTION public.get_current_staff()
RETURNS TABLE(id uuid, business_id uuid, role text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $fn$
BEGIN
  RETURN QUERY
  SELECT s.id, s.business_id, s.role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    -- Fail closed: a member is active only when neither flag is false. Legacy
    -- NULL is treated as unset, so whichever flag carries the value governs.
    AND s.is_active IS TRUE
    AND s.active IS TRUE;
END;
$fn$;

REVOKE ALL ON FUNCTION public.get_current_staff() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_current_staff() TO authenticated;
