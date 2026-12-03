-- The legacy businesses_own_update policy permits any active business
-- member to update the entire business row. A second owner/manager policy
-- cannot narrow it because permissive RLS policies are OR-combined.
--
-- Replace the broad policy with role-scoped management and column grants.
-- Billing/plan/identity/structure fields remain server-managed; owners and
-- managers may edit business profile and locale fields.

DROP POLICY IF EXISTS businesses_own_update ON public.businesses;
DROP POLICY IF EXISTS businesses_owner_manager_update ON public.businesses;

CREATE POLICY businesses_owner_manager_update
ON public.businesses
FOR UPDATE
TO authenticated
USING (
  id IN (
    SELECT s.business_id
    FROM public.get_current_staff() AS s
    WHERE s.role IN ('owner', 'admin', 'manager')
  )
)
WITH CHECK (
  id IN (
    SELECT s.business_id
    FROM public.get_current_staff() AS s
    WHERE s.role IN ('owner', 'admin', 'manager')
  )
);

REVOKE UPDATE ON TABLE public.businesses FROM PUBLIC, anon, authenticated;

DO $revoke_column_grants$
DECLARE
  v_column text;
BEGIN
  FOR v_column IN
    SELECT column_name
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'businesses'
  LOOP
    EXECUTE format(
      'REVOKE UPDATE (%I) ON TABLE public.businesses FROM PUBLIC, anon, authenticated',
      v_column
    );
  END LOOP;
END;
$revoke_column_grants$;

GRANT UPDATE (
  name,
  industry,
  logo_url,
  address,
  phone,
  website,
  slug,
  brand_name,
  brand_tagline,
  brand_colors,
  primary_platform,
  base_currency,
  operating_country_code,
  legal_country_code,
  locale,
  timezone,
  country_source
) ON TABLE public.businesses TO authenticated;

DO $optional_profile_columns$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'businesses'
      AND column_name = 'billing_country_code'
  ) THEN
    EXECUTE 'GRANT UPDATE (billing_country_code) ON TABLE public.businesses TO authenticated';
  END IF;

  IF EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'businesses'
      AND column_name = 'country_confirmed_at'
  ) THEN
    EXECUTE 'GRANT UPDATE (country_confirmed_at) ON TABLE public.businesses TO authenticated';
  END IF;
END;
$optional_profile_columns$;

COMMENT ON POLICY businesses_owner_manager_update ON public.businesses IS
  'Only active owners, admins and managers may edit business profile/locale fields. Column grants separately deny billing, plan, identity and structural mutations.';
