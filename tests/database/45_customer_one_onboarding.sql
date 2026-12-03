-- Customer One onboarding contract.
-- Runs only against the ephemeral CI database. The transaction is rolled back;
-- it never creates a production account or business.
--
-- Proves the canonical authenticated onboarding RPC creates a locale-aligned
-- business, seeds the country-correct defaults, and creates the default Chat
-- channel with the owner as a member.

BEGIN;

INSERT INTO auth.users (id, email)
VALUES (
  '45000000-0000-4000-8000-000000000001',
  'customer-one-onboarding@avenize.test'
)
ON CONFLICT (id) DO NOTHING;

CREATE TEMP TABLE customer_one_onboarding_result (
  business_id uuid NOT NULL,
  staff_id uuid NOT NULL
);
CREATE TEMP TABLE customer_one_foreign_org (
  organization_id uuid NOT NULL
);
WITH created AS (
  INSERT INTO public.organizations (name)
  VALUES ('Customer One Isolation Target')
  RETURNING id
)
INSERT INTO customer_one_foreign_org (organization_id)
SELECT id FROM created;

GRANT INSERT, SELECT ON customer_one_onboarding_result TO authenticated;
GRANT SELECT ON customer_one_foreign_org TO authenticated;

SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '45000000-0000-4000-8000-000000000001',
    'role', 'authenticated'
  )::text,
  true
);

SET LOCAL ROLE authenticated;

INSERT INTO customer_one_onboarding_result (business_id, staff_id)
SELECT p_business_id, p_staff_id
FROM public.create_business_and_owner(
  'Customer One Test Business',
  'services',
  'Customer One Owner',
  'Owner'
);

RESET ROLE;

DO $assertions$
DECLARE
  v_business_id uuid;
  v_staff_id uuid;
  v_currency text;
  v_country text;
  v_timezone text;
  v_country_source text;
  v_locale text;
  v_channel_id uuid;
  v_organization_id uuid;
BEGIN
  SELECT business_id, staff_id
    INTO v_business_id, v_staff_id
  FROM customer_one_onboarding_result;

  IF v_business_id IS NULL OR v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Customer One onboarding did not return business and owner IDs';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff
    WHERE id = v_staff_id
      AND business_id = v_business_id
      AND user_id = '45000000-0000-4000-8000-000000000001'
      AND role = 'owner'
  ) THEN
    RAISE EXCEPTION 'Customer One owner staff membership is missing or mis-scoped';
  END IF;

  SELECT organization_id, base_currency, operating_country_code, timezone, country_source, locale
    INTO v_organization_id, v_currency, v_country, v_timezone, v_country_source, v_locale
  FROM public.businesses
  WHERE id = v_business_id;

  IF NOT EXISTS (
    SELECT 1 FROM public.organization_memberships
    WHERE organization_id = v_organization_id
      AND user_id = '45000000-0000-4000-8000-000000000001'
      AND role = 'group_owner'
      AND is_active = true
  ) THEN
    RAISE EXCEPTION 'Customer One organization owner membership is missing';
  END IF;

  IF has_function_privilege(
       'anon',
       'public.create_business_and_owner(text,text,text,text)',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'Anonymous execution of owner onboarding RPC must remain revoked';
  END IF;

  IF NOT has_function_privilege(
       'authenticated',
       'public.create_business_and_owner(text,text,text,text)',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'Authenticated execution of owner onboarding RPC is missing';
  END IF;

  IF v_currency IS DISTINCT FROM 'NGN'
     OR v_country IS DISTINCT FROM 'NG'
     OR v_timezone IS DISTINCT FROM 'Africa/Lagos'
     OR v_country_source IS DISTINCT FROM 'organization_default'
     OR v_locale IS DISTINCT FROM 'en-NG' THEN
    RAISE EXCEPTION
      'Customer One locale defaults are incorrect: currency %, country %, timezone %, source %, locale %',
      v_currency, v_country, v_timezone, v_country_source, v_locale;
  END IF;

  SELECT id INTO v_channel_id
  FROM public.channels
  WHERE business_id = v_business_id
    AND name = 'general'
    AND type = 'public';

  IF v_channel_id IS NULL THEN
    RAISE EXCEPTION 'Customer One default public #general channel was not created';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.channel_members
    WHERE channel_id = v_channel_id
      AND staff_id = v_staff_id
      AND role = 'owner'
  ) THEN
    RAISE EXCEPTION 'Customer One owner was not added to the default #general channel';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.tax_configurations
    WHERE business_id = v_business_id
      AND tax_type = 'vat'
      AND name = 'Nigeria VAT'
      AND rate_percentage = 7.5
      AND is_active = true
  ) THEN
    RAISE EXCEPTION 'Nigeria VAT default was not seeded for a Nigeria business';
  END IF;

  RAISE NOTICE 'PASS: Customer One business locale, owner membership, default Chat channel, and Nigeria tax defaults';
END
$assertions$;

-- A signed-in user may edit their own profile, but must never move their
-- membership into another tenant or rebind it to another auth identity.
SET LOCAL ROLE authenticated;

DO $identity_assertions$
DECLARE
  v_staff_id uuid;
BEGIN
  SELECT staff_id INTO v_staff_id
  FROM customer_one_onboarding_result;

  BEGIN
    UPDATE public.staff
    SET business_id = gen_random_uuid()
    WHERE id = v_staff_id;
    RAISE EXCEPTION 'Expected staff business_id mutation to be rejected';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN NULL;
  END;

  BEGIN
    UPDATE public.staff
    SET user_id = gen_random_uuid()
    WHERE id = v_staff_id;
    RAISE EXCEPTION 'Expected staff user_id mutation to be rejected';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN NULL;
  END;

  BEGIN
    UPDATE public.businesses
    SET organization_id = (
      SELECT organization_id FROM customer_one_foreign_org
    )
    WHERE id = (
      SELECT business_id FROM customer_one_onboarding_result
    );
    RAISE EXCEPTION 'Expected unauthorized organization transfer to be rejected';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN NULL;
  END;
END
$identity_assertions$;

RESET ROLE;

-- A non-Nigerian organization must not inherit the Nigeria VAT default.
CREATE TEMP TABLE customer_one_non_ng_business (business_id uuid NOT NULL);
WITH org AS (
  INSERT INTO public.organizations (
    name, country_code, default_currency_code, default_timezone
  )
  VALUES ('Customer One Non-Nigeria Tax Fixture', 'GB', 'GBP', 'Europe/London')
  RETURNING id
),
business AS (
  INSERT INTO public.businesses (
    name, organization_id, entity_type, base_currency,
    operating_country_code, timezone, country_source, locale
  )
  SELECT
    'Customer One Non-Nigeria Tax Fixture',
    org.id,
    'company',
    'GBP',
    'GB',
    'Europe/London',
    'organization_default',
    'en-GB'
  FROM org
  RETURNING id
)
INSERT INTO customer_one_non_ng_business (business_id)
SELECT id FROM business;

DO $non_ng_tax_assertions$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.tax_configurations tc
    WHERE tc.business_id = (
      SELECT business_id FROM customer_one_non_ng_business
    )
      AND tc.tax_type = 'vat'
      AND tc.name = 'Nigeria VAT'
      AND tc.is_active = true
  ) THEN
    RAISE EXCEPTION 'Nigeria VAT must not be seeded for a non-Nigerian business';
  END IF;

  RAISE NOTICE 'PASS: non-Nigerian business does not inherit Nigeria VAT';
END
$non_ng_tax_assertions$;

DO $identity_postconditions$
DECLARE
  v_business_id uuid;
  v_staff_id uuid;
BEGIN
  SELECT business_id, staff_id
    INTO v_business_id, v_staff_id
  FROM customer_one_onboarding_result;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff
    WHERE id = v_staff_id
      AND business_id = v_business_id
      AND user_id = '45000000-0000-4000-8000-000000000001'
  ) THEN
    RAISE EXCEPTION 'Staff identity or tenant binding changed after rejected update';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.businesses b
    JOIN public.organization_memberships om
      ON om.organization_id = b.organization_id
    WHERE b.id = v_business_id
      AND om.user_id = '45000000-0000-4000-8000-000000000001'
      AND om.role = 'group_owner'
      AND om.is_active = true
  ) THEN
    RAISE EXCEPTION 'Business was transferred out of its authorized organization';
  END IF;

  RAISE NOTICE 'PASS: authenticated owner cannot mutate staff identity or transfer business into a foreign organization';
END
$identity_postconditions$;

ROLLBACK;
