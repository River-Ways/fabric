-- Keep each new business aligned with the organization defaults created
-- in the same onboarding transaction. In the Nigeria-first launch, this means
-- NG / NGN / Africa/Lagos instead of the businesses table's generic USD default.
--
-- This changes only future onboarding writes. It does not rewrite existing
-- businesses or apply anything to production from this PR.

-- These fields exist in production but were missing from the replayable
-- migration chain. Add them idempotently before the onboarding RPC writes them.
ALTER TABLE public.businesses
  ADD COLUMN IF NOT EXISTS country_source text,
  ADD COLUMN IF NOT EXISTS locale text;

-- The live entitlement model supports one aggregate row per business
-- (feature is nullable). The historical table-creation migration made feature
-- NOT NULL, which breaks the canonical business-default trigger on a clean
-- migration replay. Align the replayed schema with the live aggregate model.
ALTER TABLE public.business_entitlements
  ALTER COLUMN feature DROP NOT NULL;

-- The canonical entitlement model is one aggregate row per business;
-- payment synchronization and onboarding both use ON CONFLICT (business_id).
-- The historical bootstrap migration left only UNIQUE(business_id, feature),
-- which is incompatible with the live schema and canonical writers.
ALTER TABLE public.business_entitlements
  DROP CONSTRAINT IF EXISTS business_entitlements_business_id_feature_key;

CREATE UNIQUE INDEX IF NOT EXISTS business_entitlements_business_id_key
  ON public.business_entitlements (business_id);

COMMENT ON COLUMN public.businesses.country_source IS
  'Records whether the operating country was owner-confirmed or inherited from organization defaults.';

CREATE OR REPLACE FUNCTION public.create_business_and_owner(
  p_business_name text,
  p_industry text DEFAULT NULL::text,
  p_staff_name text DEFAULT NULL::text,
  p_job_title text DEFAULT NULL::text
)
RETURNS TABLE(p_business_id uuid, p_staff_id uuid)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_user_id uuid := auth.uid();
  v_user_email text;
  v_org_id uuid;
  v_business_id uuid;
  v_staff_id uuid;
  v_existing_business uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF nullif(trim(coalesce(p_business_name, '')), '') IS NULL THEN
    RAISE EXCEPTION 'Business name is required' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(v_user_id::text, 0));

  SELECT s.business_id
    INTO v_existing_business
  FROM public.staff s
  WHERE s.user_id = v_user_id
  ORDER BY s.created_at ASC
  LIMIT 1;

  IF v_existing_business IS NOT NULL THEN
    RAISE EXCEPTION 'User already belongs to a business';
  END IF;

  SELECT u.email INTO v_user_email
  FROM auth.users u
  WHERE u.id = v_user_id;
  v_user_email := coalesce(nullif(trim(v_user_email), ''), nullif(trim(auth.jwt() ->> 'email'), ''), '');

  IF v_user_email = '' THEN
    RAISE EXCEPTION 'Authenticated account has no email address' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.organizations (name)
  VALUES (trim(p_business_name))
  RETURNING id INTO v_org_id;

  INSERT INTO public.businesses (
    name,
    industry,
    organization_id,
    entity_type,
    base_currency,
    operating_country_code,
    timezone,
    country_source,
    locale
  )
  SELECT
    trim(p_business_name),
    nullif(trim(p_industry), ''),
    o.id,
    'company',
    coalesce(nullif(upper(trim(o.default_currency_code)), ''), 'NGN'),
    nullif(upper(trim(o.country_code)), ''),
    nullif(trim(o.default_timezone), ''),
    'organization_default',
    CASE WHEN upper(trim(o.country_code)) = 'NG' THEN 'en-NG' ELSE NULL END
  FROM public.organizations o
  WHERE o.id = v_org_id
  RETURNING id INTO v_business_id;

  INSERT INTO public.organization_memberships (organization_id, user_id, role, is_active)
  VALUES (v_org_id, v_user_id, 'group_owner', true)
  ON CONFLICT (organization_id, user_id) DO UPDATE
    SET role = 'group_owner', is_active = true, updated_at = now();

  INSERT INTO public.staff (
    business_id, user_id, name, full_name, email, role, job_title,
    member_kind, onboarding_completed, is_active, active
  )
  VALUES (
    v_business_id,
    v_user_id,
    coalesce(nullif(trim(p_staff_name), ''), v_user_email),
    nullif(trim(p_staff_name), ''),
    v_user_email,
    'owner',
    coalesce(nullif(trim(p_job_title), ''), 'Owner'),
    'owner',
    true,
    true,
    true
  )
  RETURNING id INTO v_staff_id;

  -- Create the default workspace channel only after the owner staff row
  -- exists, because channels.created_by references staff(id). This keeps the
  -- default chat entrypoint inside the same atomic onboarding transaction.
  INSERT INTO public.channels (
    business_id, name, description, type, created_by
  )
  VALUES (
    v_business_id,
    'general',
    'Company-wide announcements and updates',
    'public',
    v_staff_id
  )
  ON CONFLICT (business_id, name) DO NOTHING;

  -- Existing channels are retained, but the new owner is always a member.
  INSERT INTO public.channel_members (channel_id, staff_id, role)
  SELECT c.id, v_staff_id, 'owner'
  FROM public.channels c
  WHERE c.business_id = v_business_id
    AND c.name = 'general'
  ON CONFLICT (channel_id, staff_id) DO NOTHING;

  RETURN QUERY SELECT v_business_id, v_staff_id;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.create_business_and_owner(text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_business_and_owner(text, text, text, text) TO authenticated;

COMMENT ON FUNCTION public.create_business_and_owner(text, text, text, text)
IS 'Atomically creates an organization, locale-aligned business, organization owner membership, owner staff record, and default general-channel membership from auth.uid().';


-- Do not seed Nigeria VAT for a business whose operating country is not NG.
-- For an unknown or non-Nigerian country, leave tax setup empty so the owner
-- must configure the correct local tax rules before using finance workflows.
CREATE OR REPLACE FUNCTION public.handle_new_business_defaults()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  INSERT INTO public.business_entitlements (business_id)
  VALUES (NEW.id)
  ON CONFLICT (business_id) DO NOTHING;

  INSERT INTO public.business_branding (business_id)
  VALUES (NEW.id)
  ON CONFLICT (business_id) DO NOTHING;

  INSERT INTO public.tax_configurations (
    business_id, tax_type, name, rate_percentage, is_active
  )
  SELECT NEW.id, 'vat', 'Nigeria VAT', 7.5, true
  WHERE NEW.operating_country_code = 'NG'
    AND NOT EXISTS (
      SELECT 1
      FROM public.tax_configurations tc
      WHERE tc.business_id = NEW.id
        AND tc.is_active = true
    );

  RETURN NEW;
END;
$function$;

-- The production trigger existed as live-schema drift but was absent from the
-- replayable migration chain. Recreate it explicitly so every new business
-- receives baseline entitlements, branding, and country-correct tax defaults.
DROP TRIGGER IF EXISTS on_business_created_defaults ON public.businesses;
CREATE TRIGGER on_business_created_defaults
AFTER INSERT ON public.businesses
FOR EACH ROW
EXECUTE FUNCTION public.handle_new_business_defaults();
