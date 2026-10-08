-- Security hardening: pin SECURITY DEFINER search paths and preserve least privilege.
-- DROP first: 20260927031927 widens this function's TABLE columns and CREATE OR
-- REPLACE cannot change OUT parameter names, so replaying this file over a
-- fully-migrated database aborted here.
DROP FUNCTION IF EXISTS public.get_organization_operating_structure(uuid);

CREATE OR REPLACE FUNCTION public.get_organization_operating_structure(p_organization_id uuid)
RETURNS TABLE(organization_id uuid,business_id uuid,business_name text,entity_type text,parent_business_id uuid,legal_entity_id uuid,legal_name text,operating_unit_id uuid,operating_unit_code text,operating_unit_name text,unit_type text,location_id uuid,location_name text,country_code text,timezone text)
LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $function$
  SELECT b.organization_id,b.id,b.name,b.entity_type,b.parent_business_id,le.id,le.legal_name,ou.id,ou.code,ou.name,ou.unit_type,bl.id,bl.name,
         COALESCE(bl.country_code,le.country_code,b.operating_country_code),
         COALESCE(bl.timezone,le.timezone,b.timezone)
  FROM public.businesses b
  LEFT JOIN public.legal_entities le ON le.business_id=b.id
  LEFT JOIN public.operating_units ou ON ou.business_id=b.id AND ou.status='active'
  LEFT JOIN public.business_locations bl ON bl.id=ou.location_id
  WHERE b.organization_id=p_organization_id
    AND EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=p_organization_id AND om.user_id=(select auth.uid()) AND om.is_active)
  ORDER BY b.name,ou.name;
$function$;

-- CREATE OR REPLACE cannot change a function's OUT parameter names. 20260926224005
-- already created this with named TABLE columns, so redeclaring it anonymously
-- raised "cannot change return type of existing function" on any re-apply (the
-- migration replay is run twice). DROP first so the hardened definition replaces
-- the earlier one cleanly; the signature is identical, only search_path differs.
DROP FUNCTION IF EXISTS public.get_organization_consolidation_scope(uuid);

CREATE OR REPLACE FUNCTION public.get_organization_consolidation_scope(p_organization_id uuid)
RETURNS TABLE(business_id uuid,entity_type text,parent_business_id uuid)
LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $function$
  SELECT b.id,b.entity_type,b.parent_business_id
  FROM public.businesses b
  WHERE b.organization_id=p_organization_id
    AND EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=p_organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin'))
  ORDER BY b.parent_business_id NULLS FIRST,b.name;
$function$;

CREATE OR REPLACE FUNCTION public.validate_global_business_structure_links()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_business_org uuid; v_legal_org uuid; v_location_business uuid;
BEGIN
  IF TG_TABLE_NAME='legal_entities' THEN
    IF NEW.business_id IS NOT NULL THEN
      SELECT organization_id INTO v_business_org FROM public.businesses WHERE id=NEW.business_id;
      IF v_business_org IS NULL OR v_business_org<>NEW.organization_id THEN
        RAISE EXCEPTION 'Legal entity business must belong to the same organization.' USING ERRCODE='23514';
      END IF;
    END IF;
  ELSIF TG_TABLE_NAME='operating_units' THEN
    IF NEW.business_id IS NOT NULL THEN
      SELECT organization_id INTO v_business_org FROM public.businesses WHERE id=NEW.business_id;
      IF v_business_org IS NULL OR v_business_org<>NEW.organization_id THEN
        RAISE EXCEPTION 'Operating unit business must belong to the same organization.' USING ERRCODE='23514';
      END IF;
    END IF;
    IF NEW.legal_entity_id IS NOT NULL THEN
      SELECT organization_id INTO v_legal_org FROM public.legal_entities WHERE id=NEW.legal_entity_id;
      IF v_legal_org IS NULL OR v_legal_org<>NEW.organization_id THEN
        RAISE EXCEPTION 'Operating unit legal entity must belong to the same organization.' USING ERRCODE='23514';
      END IF;
    END IF;
    IF NEW.location_id IS NOT NULL THEN
      SELECT business_id INTO v_location_business FROM public.business_locations WHERE id=NEW.location_id;
      IF NEW.business_id IS NOT NULL AND (v_location_business IS NULL OR v_location_business<>NEW.business_id) THEN
        RAISE EXCEPTION 'Operating unit location must belong to the same business.' USING ERRCODE='23514';
      END IF;
    END IF;
  END IF;
  RETURN NEW;
END
$function$;

REVOKE ALL ON FUNCTION public.get_organization_operating_structure(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.get_organization_consolidation_scope(uuid) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.validate_global_business_structure_links() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_organization_operating_structure(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_organization_consolidation_scope(uuid) TO authenticated;
