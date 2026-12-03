-- Re-apply the business column privilege boundary after the historical
-- 998_create_all_missing_tables.sql blanket table grants.
--
-- 20261203260000 correctly revokes protected billing/identity/structure
-- columns and grants only profile fields. The lexically-later 998 migration
-- restores broad UPDATE privileges, so this final migration must close them
-- again. RLS policies still restrict profile edits to active owners/admins/
-- managers; these grants only determine which columns those roles may edit.

REVOKE UPDATE ON TABLE public.businesses FROM PUBLIC, anon, authenticated;

DO $revoke_business_columns$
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
$revoke_business_columns$;

DO $grant_business_profile_columns$
DECLARE
  v_column text;
BEGIN
  FOREACH v_column IN ARRAY ARRAY[
    'name',
    'industry',
    'logo_url',
    'address',
    'phone',
    'website',
    'slug',
    'brand_name',
    'brand_tagline',
    'brand_colors',
    'primary_platform',
    'base_currency',
    'operating_country_code',
    'legal_country_code',
    'locale',
    'timezone',
    'country_source',
    'billing_country_code',
    'country_confirmed_at'
  ] LOOP
    IF EXISTS (
      SELECT 1
      FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'businesses'
        AND column_name = v_column
    ) THEN
      EXECUTE format(
        'GRANT UPDATE (%I) ON TABLE public.businesses TO authenticated',
        v_column
      );
    END IF;
  END LOOP;
END;
$grant_business_profile_columns$;
