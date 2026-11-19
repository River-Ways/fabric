-- Keep the canonical accessible-business resolver aligned with the shared
-- null-as-active contract used by Edge and client-side staff resolution.
CREATE OR REPLACE FUNCTION public.get_current_accessible_businesses()
RETURNS TABLE(business_id uuid, organization_id uuid, access_role text, access_reason text)
LANGUAGE sql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $function$
  SELECT DISTINCT s.business_id,
         b.organization_id,
         s.role,
         'direct_membership'::text
  FROM public.staff s
  JOIN public.businesses b ON b.id = s.business_id
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true)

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
$function$;

REVOKE ALL ON FUNCTION public.get_current_accessible_businesses() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_current_accessible_businesses() TO authenticated;

DROP POLICY IF EXISTS organizations_select_member ON public.organizations;
CREATE POLICY organizations_select_member
ON public.organizations
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1 FROM public.organization_memberships om
    WHERE om.organization_id = organizations.id
      AND om.user_id = auth.uid()
      AND om.is_active = true
  )
  OR EXISTS (
    SELECT 1
    FROM public.staff s
    JOIN public.businesses b ON b.id = s.business_id
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true)
      AND b.organization_id = organizations.id
  )
);

COMMENT ON FUNCTION public.get_current_accessible_businesses() IS
  'Server-side hierarchy-aware access resolver. Direct staff membership treats NULL activity flags as active and either explicit false as inactive; group_owner/group_admin receive organization-wide business scope.';

DO $verify$
DECLARE
  v_definition text;
  v_policy text;
BEGIN
  SELECT pg_get_functiondef('public.get_current_accessible_businesses()'::regprocedure)
    INTO v_definition;
  SELECT qual INTO v_policy FROM pg_policies
   WHERE schemaname='public' AND tablename='organizations'
     AND policyname='organizations_select_member';
  IF position('COALESCE(S.ACTIVE, TRUE)' IN upper(v_definition)) = 0
     OR position('COALESCE(S.IS_ACTIVE, TRUE)' IN upper(v_definition)) = 0
     OR v_policy IS NULL
     OR position('COALESCE' IN upper(v_policy)) = 0 THEN
    RAISE EXCEPTION 'accessible-business resolver and organization policy do not share the nullable active-flag contract';
  END IF;
  IF NOT has_function_privilege('authenticated','public.get_current_accessible_businesses()','EXECUTE')
     OR has_function_privilege('anon','public.get_current_accessible_businesses()','EXECUTE') THEN
    RAISE EXCEPTION 'accessible-business resolver grants are not authenticated-only';
  END IF;
END
$verify$;

NOTIFY pgrst, 'reload schema';
