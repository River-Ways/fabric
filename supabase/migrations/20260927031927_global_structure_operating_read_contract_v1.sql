-- Extend the operating-structure read contract with parent operating units.
-- The function is dropped/recreated because PostgreSQL cannot change OUT parameter types in place.
DROP FUNCTION IF EXISTS public.get_organization_operating_structure(uuid);

CREATE FUNCTION public.get_organization_operating_structure(p_organization_id uuid)
RETURNS TABLE(
  organization_id uuid,business_id uuid,business_name text,entity_type text,parent_business_id uuid,
  legal_entity_id uuid,legal_name text,operating_unit_id uuid,operating_unit_code text,operating_unit_name text,
  unit_type text,parent_operating_unit_id uuid,location_id uuid,location_name text,country_code text,timezone text
)
LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $function$
  SELECT
    b.organization_id,b.id,b.name,b.entity_type,b.parent_business_id,
    COALESCE(le_unit.id,le_business.id),
    COALESCE(le_unit.legal_name,le_business.legal_name),
    ou.id,ou.code,ou.name,ou.unit_type,ou.parent_operating_unit_id,
    bl.id,bl.name,
    COALESCE(bl.country_code,le_unit.country_code,le_business.country_code,b.operating_country_code),
    COALESCE(bl.timezone,le_unit.timezone,le_business.timezone,b.timezone)
  FROM public.businesses b
  LEFT JOIN public.legal_entities le_business ON le_business.business_id=b.id
  LEFT JOIN public.operating_units ou ON ou.business_id=b.id AND ou.status='active'
  LEFT JOIN public.legal_entities le_unit ON le_unit.id=ou.legal_entity_id
  LEFT JOIN public.business_locations bl ON bl.id=ou.location_id
  WHERE b.organization_id=p_organization_id
    AND EXISTS (
      SELECT 1 FROM public.organization_memberships om
      WHERE om.organization_id=p_organization_id
        AND om.user_id=(select auth.uid())
        AND om.is_active
    )
  ORDER BY b.name,ou.name;
$function$;

REVOKE ALL ON FUNCTION public.get_organization_operating_structure(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_organization_operating_structure(uuid) TO authenticated;
