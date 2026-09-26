-- Enforce same-organization links across legal entities, operating units and locations.
CREATE OR REPLACE FUNCTION public.validate_global_business_structure_links()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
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

DROP TRIGGER IF EXISTS validate_legal_entity_structure_links ON public.legal_entities;
CREATE TRIGGER validate_legal_entity_structure_links
BEFORE INSERT OR UPDATE ON public.legal_entities
FOR EACH ROW EXECUTE FUNCTION public.validate_global_business_structure_links();

DROP TRIGGER IF EXISTS validate_operating_unit_structure_links ON public.operating_units;
CREATE TRIGGER validate_operating_unit_structure_links
BEFORE INSERT OR UPDATE ON public.operating_units
FOR EACH ROW EXECUTE FUNCTION public.validate_global_business_structure_links();

REVOKE ALL ON FUNCTION public.validate_global_business_structure_links() FROM PUBLIC, anon, authenticated;
