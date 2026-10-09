-- Global business structure v1: explicit legal-entity and operating-unit boundaries.
-- A business remains the existing tenant/runtime boundary; these tables add the
-- legal/reporting structure required for multi-company and global operations.

CREATE TABLE IF NOT EXISTS public.legal_entities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  business_id uuid UNIQUE REFERENCES public.businesses(id) ON DELETE SET NULL,
  legal_name text NOT NULL,
  registration_number text,
  tax_identifier text,
  country_code text NOT NULL DEFAULT 'NG',
  currency_code text NOT NULL DEFAULT 'NGN',
  timezone text NOT NULL DEFAULT 'Africa/Lagos',
  fiscal_year_start_month smallint NOT NULL DEFAULT 1 CHECK (fiscal_year_start_month BETWEEN 1 AND 12),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended','archived')),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS legal_entities_org_idx ON public.legal_entities(organization_id);
CREATE INDEX IF NOT EXISTS legal_entities_business_idx ON public.legal_entities(business_id);

CREATE TABLE IF NOT EXISTS public.operating_units (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id uuid NOT NULL REFERENCES public.organizations(id) ON DELETE CASCADE,
  business_id uuid REFERENCES public.businesses(id) ON DELETE SET NULL,
  legal_entity_id uuid REFERENCES public.legal_entities(id) ON DELETE SET NULL,
  parent_operating_unit_id uuid REFERENCES public.operating_units(id) ON DELETE RESTRICT,
  location_id uuid REFERENCES public.business_locations(id) ON DELETE SET NULL,
  code text NOT NULL,
  name text NOT NULL,
  unit_type text NOT NULL DEFAULT 'business' CHECK (unit_type IN ('business','division','department','branch','cost_center','profit_center')),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended','archived')),
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (organization_id, code)
);
CREATE INDEX IF NOT EXISTS operating_units_org_idx ON public.operating_units(organization_id);
CREATE INDEX IF NOT EXISTS operating_units_business_idx ON public.operating_units(business_id);
CREATE INDEX IF NOT EXISTS operating_units_legal_entity_idx ON public.operating_units(legal_entity_id);
CREATE INDEX IF NOT EXISTS operating_units_parent_idx ON public.operating_units(parent_operating_unit_id);

ALTER TABLE public.organizations
  ADD COLUMN IF NOT EXISTS legal_name text,
  ADD COLUMN IF NOT EXISTS country_code text,
  ADD COLUMN IF NOT EXISTS default_currency_code text,
  ADD COLUMN IF NOT EXISTS default_timezone text,
  ADD COLUMN IF NOT EXISTS fiscal_year_start_month smallint,
  ADD COLUMN IF NOT EXISTS status text;

UPDATE public.organizations
SET legal_name = COALESCE(legal_name, name),
    country_code = COALESCE(country_code, 'NG'),
    default_currency_code = COALESCE(default_currency_code, 'NGN'),
    default_timezone = COALESCE(default_timezone, 'Africa/Lagos'),
    fiscal_year_start_month = COALESCE(fiscal_year_start_month, 1),
    status = COALESCE(status, 'active');

-- The operating-structure functions below resolve a business's jurisdiction from
-- these columns, and three later migrations read them too, but no migration ever
-- created them: every reference failed with `column b.<name> does not exist`,
-- aborting the whole file and dropping the operating-structure functions with it.
-- Created after the organizations block because the backfill reads that table.
ALTER TABLE public.businesses
  ADD COLUMN IF NOT EXISTS operating_country_code text,
  ADD COLUMN IF NOT EXISTS legal_country_code text,
  ADD COLUMN IF NOT EXISTS timezone text;

-- Backfill from the owning organization so the structure reads are never null.
UPDATE public.businesses b
SET operating_country_code = COALESCE(b.operating_country_code, o.country_code, 'NG'),
    legal_country_code     = COALESCE(b.legal_country_code, o.country_code, 'NG'),
    timezone               = COALESCE(b.timezone, o.default_timezone, 'Africa/Lagos')
FROM public.organizations o
WHERE o.id = b.organization_id
  AND (b.operating_country_code IS NULL OR b.legal_country_code IS NULL OR b.timezone IS NULL);

ALTER TABLE public.organizations
  ALTER COLUMN country_code SET DEFAULT 'NG',
  ALTER COLUMN default_currency_code SET DEFAULT 'NGN',
  ALTER COLUMN default_timezone SET DEFAULT 'Africa/Lagos',
  ALTER COLUMN fiscal_year_start_month SET DEFAULT 1,
  ALTER COLUMN status SET DEFAULT 'active';

ALTER TABLE public.organizations DROP CONSTRAINT IF EXISTS organizations_fiscal_year_start_month_check;
ALTER TABLE public.organizations ADD CONSTRAINT organizations_fiscal_year_start_month_check CHECK (fiscal_year_start_month BETWEEN 1 AND 12);
ALTER TABLE public.organizations DROP CONSTRAINT IF EXISTS organizations_status_check;
ALTER TABLE public.organizations ADD CONSTRAINT organizations_status_check CHECK (status IN ('active','suspended','archived'));

ALTER TABLE public.business_locations
  ADD COLUMN IF NOT EXISTS country_code text,
  ADD COLUMN IF NOT EXISTS region_code text,
  ADD COLUMN IF NOT EXISTS city text,
  ADD COLUMN IF NOT EXISTS postal_code text,
  ADD COLUMN IF NOT EXISTS timezone text,
  ADD COLUMN IF NOT EXISTS location_type text;
ALTER TABLE public.business_locations DROP CONSTRAINT IF EXISTS business_locations_location_type_check;
ALTER TABLE public.business_locations ADD CONSTRAINT business_locations_location_type_check
  CHECK (location_type IS NULL OR location_type IN ('hq','branch','warehouse','store','office','site','other'));

ALTER TABLE public.legal_entities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.legal_entities FORCE ROW LEVEL SECURITY;
ALTER TABLE public.operating_units ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.operating_units FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS legal_entities_select_member ON public.legal_entities;
CREATE POLICY legal_entities_select_member ON public.legal_entities FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=legal_entities.organization_id AND om.user_id=auth.uid() AND om.is_active)
  OR EXISTS (SELECT 1 FROM public.staff s JOIN public.businesses b ON b.id=s.business_id WHERE s.user_id=auth.uid() AND s.active=true AND b.organization_id=legal_entities.organization_id)
);
DROP POLICY IF EXISTS legal_entities_write_admin ON public.legal_entities;
CREATE POLICY legal_entities_write_admin ON public.legal_entities FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=legal_entities.organization_id AND om.user_id=auth.uid() AND om.is_active AND om.role IN ('group_owner','group_admin')))
WITH CHECK (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=legal_entities.organization_id AND om.user_id=auth.uid() AND om.is_active AND om.role IN ('group_owner','group_admin')));

DROP POLICY IF EXISTS operating_units_select_member ON public.operating_units;
CREATE POLICY operating_units_select_member ON public.operating_units FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=operating_units.organization_id AND om.user_id=auth.uid() AND om.is_active)
  OR EXISTS (SELECT 1 FROM public.staff s JOIN public.businesses b ON b.id=s.business_id WHERE s.user_id=auth.uid() AND s.active=true AND b.organization_id=operating_units.organization_id)
);
DROP POLICY IF EXISTS operating_units_write_admin ON public.operating_units;
CREATE POLICY operating_units_write_admin ON public.operating_units FOR ALL TO authenticated
USING (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=operating_units.organization_id AND om.user_id=auth.uid() AND om.is_active AND om.role IN ('group_owner','group_admin')))
WITH CHECK (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=operating_units.organization_id AND om.user_id=auth.uid() AND om.is_active AND om.role IN ('group_owner','group_admin')));

-- DROP first: 20260927031927_global_structure_operating_read_contract_v1 widens
-- this function's TABLE columns (adds parent_operating_unit_id), and CREATE OR
-- REPLACE cannot change OUT parameter names — so replaying this earlier file over
-- a fully-migrated database aborted at this line.
DROP FUNCTION IF EXISTS public.get_organization_operating_structure(uuid);

CREATE OR REPLACE FUNCTION public.get_organization_operating_structure(p_organization_id uuid)
RETURNS TABLE(organization_id uuid,business_id uuid,business_name text,entity_type text,parent_business_id uuid,legal_entity_id uuid,legal_name text,operating_unit_id uuid,operating_unit_code text,operating_unit_name text,unit_type text,location_id uuid,location_name text,country_code text,timezone text)
LANGUAGE sql SECURITY DEFINER SET search_path TO public, pg_temp AS $function$
  SELECT b.organization_id,b.id,b.name,b.entity_type,b.parent_business_id,le.id,le.legal_name,ou.id,ou.code,ou.name,ou.unit_type,bl.id,bl.name,
         COALESCE(bl.country_code,le.country_code,b.operating_country_code),
         COALESCE(bl.timezone,le.timezone,b.timezone)
  FROM public.businesses b
  LEFT JOIN public.legal_entities le ON le.business_id=b.id
  LEFT JOIN public.operating_units ou ON ou.business_id=b.id AND ou.status='active'
  LEFT JOIN public.business_locations bl ON bl.id=ou.location_id
  WHERE b.organization_id=p_organization_id
    AND EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=p_organization_id AND om.user_id=auth.uid() AND om.is_active)
  ORDER BY b.name,ou.name;
$function$;
REVOKE ALL ON FUNCTION public.get_organization_operating_structure(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_organization_operating_structure(uuid) TO authenticated;

-- DROP first: 20260926224200 hardens this function and CREATE OR REPLACE cannot
-- change OUT parameter names, so whichever definition is applied second would
-- otherwise abort on re-apply.
DROP FUNCTION IF EXISTS public.get_organization_consolidation_scope(uuid);

CREATE OR REPLACE FUNCTION public.get_organization_consolidation_scope(p_organization_id uuid)
RETURNS TABLE(business_id uuid,entity_type text,parent_business_id uuid)
LANGUAGE sql SECURITY DEFINER SET search_path TO public, pg_temp AS $function$
  SELECT b.id,b.entity_type,b.parent_business_id
  FROM public.businesses b
  WHERE b.organization_id=p_organization_id
    AND EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=p_organization_id AND om.user_id=auth.uid() AND om.is_active AND om.role IN ('group_owner','group_admin'))
  ORDER BY b.parent_business_id NULLS FIRST,b.name;
$function$;
REVOKE ALL ON FUNCTION public.get_organization_consolidation_scope(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.get_organization_consolidation_scope(uuid) TO authenticated;

DO $backfill$
DECLARE r record; le_id uuid;
BEGIN
  FOR r IN SELECT b.* FROM public.businesses b LEFT JOIN public.legal_entities le ON le.business_id=b.id WHERE le.id IS NULL LOOP
    INSERT INTO public.legal_entities(organization_id,business_id,legal_name,country_code,currency_code,timezone)
    VALUES (r.organization_id,r.id,r.name,COALESCE(r.legal_country_code,r.operating_country_code,'NG'),COALESCE(r.base_currency,'NGN'),COALESCE(r.timezone,'Africa/Lagos'))
    RETURNING id INTO le_id;
    INSERT INTO public.operating_units(organization_id,business_id,legal_entity_id,code,name,unit_type)
    VALUES (r.organization_id,r.id,le_id,COALESCE(NULLIF(regexp_replace(lower(r.name),'[^a-z0-9]+','','g'),''),'unit-'||substr(r.id::text,1,8)),r.name,'business')
    ON CONFLICT (organization_id,code) DO NOTHING;
  END LOOP;
END
$backfill$;

COMMENT ON TABLE public.legal_entities IS 'Legal/tax identity boundary distinct from an operating business unit.';
COMMENT ON TABLE public.operating_units IS 'Organizational operating/reporting units that may map to a legal entity and physical location.';
