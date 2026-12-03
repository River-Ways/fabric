-- A business owner may administer their own business, but must not move it
-- into an organization they do not administer. Otherwise organization-level
-- access resolvers would expose the business to the destination organization's
-- members even though the caller has no membership there.

CREATE OR REPLACE FUNCTION public.enforce_business_structural_immutability()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_parent_organization_id uuid;
BEGIN
  IF (NEW.organization_id IS DISTINCT FROM OLD.organization_id)
     OR (NEW.parent_business_id IS DISTINCT FROM OLD.parent_business_id)
     OR (NEW.entity_type IS DISTINCT FROM OLD.entity_type) THEN
    PERFORM 1
      FROM public.get_current_staff() gcs
      WHERE gcs.business_id = OLD.id
        AND gcs.role IN ('owner', 'admin');

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Organization structure changes require business owner/admin.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF NEW.organization_id IS NULL THEN
    RAISE EXCEPTION 'A business must remain attached to an organization.'
      USING ERRCODE = '23502';
  END IF;

  IF NEW.organization_id IS DISTINCT FROM OLD.organization_id THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.organization_memberships om
      WHERE om.organization_id = OLD.organization_id
        AND om.user_id = auth.uid()
        AND om.is_active = true
        AND om.role IN ('group_owner', 'group_admin')
    ) THEN
      RAISE EXCEPTION 'Organization transfers require group owner/admin membership in the source organization.'
        USING ERRCODE = '42501';
    END IF;

    IF NOT EXISTS (
      SELECT 1
      FROM public.organization_memberships om
      WHERE om.organization_id = NEW.organization_id
        AND om.user_id = auth.uid()
        AND om.is_active = true
        AND om.role IN ('group_owner', 'group_admin')
    ) THEN
      RAISE EXCEPTION 'Organization transfers require group owner/admin membership in the destination organization.'
        USING ERRCODE = '42501';
    END IF;
  ELSIF NEW.parent_business_id IS DISTINCT FROM OLD.parent_business_id THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.organization_memberships om
      WHERE om.organization_id = NEW.organization_id
        AND om.user_id = auth.uid()
        AND om.is_active = true
        AND om.role IN ('group_owner', 'group_admin')
    ) THEN
      RAISE EXCEPTION 'Parent changes require group owner/admin membership in the organization.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  IF NEW.parent_business_id IS NOT NULL THEN
    SELECT b.organization_id
      INTO v_parent_organization_id
    FROM public.businesses b
    WHERE b.id = NEW.parent_business_id;

    IF v_parent_organization_id IS DISTINCT FROM NEW.organization_id THEN
      RAISE EXCEPTION 'A parent business must belong to the same organization.'
        USING ERRCODE = '23514';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION public.enforce_business_structural_immutability()
IS 'Requires business owner/admin authority for structural edits, group owner/admin membership in the destination organization for organization/parent changes, and same-organization parent links.';
