-- A business owner may manage their own business, but must not be able to
-- attach it to an unrelated organization and inherit that organization's
-- organization-level visibility. Organization transfers require a trusted
-- administrative/service-role operation with its own review trail.
CREATE OR REPLACE FUNCTION public.prevent_business_organization_transfer()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
BEGIN
  -- Permit controlled migrations and trusted server-side administration.
  IF auth.role() IS NULL OR auth.role() = 'service_role'
     OR current_user IN ('postgres', 'supabase_admin') THEN
    RETURN NEW;
  END IF;

  IF NEW.organization_id IS DISTINCT FROM OLD.organization_id THEN
    RAISE EXCEPTION
      'Business organization ownership is immutable for browser roles; contact support for an authorized transfer.'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS businesses_organization_transfer_guard ON public.businesses;
CREATE TRIGGER businesses_organization_transfer_guard
BEFORE UPDATE OF organization_id ON public.businesses
FOR EACH ROW
EXECUTE FUNCTION public.prevent_business_organization_transfer();

COMMENT ON FUNCTION public.prevent_business_organization_transfer()
IS 'Prevents browser-authenticated business owners from changing organization_id and gaining visibility into an unrelated organization. Trusted service-role administration remains available.';
