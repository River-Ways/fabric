-- Customer One onboarding contract. This runs only in the ephemeral CI
-- database and rolls back every fixture; it never creates a production account.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email)
VALUES ('45000000-0000-4000-8000-000000000001', 'customer-one-onboarding@avenize.test')
ON CONFLICT (id) DO NOTHING;

UPDATE auth.users
SET email_confirmed_at = now()
WHERE id = '45000000-0000-4000-8000-000000000001';

CREATE TEMP TABLE customer_one_welcome_result (event_id uuid NOT NULL);
GRANT INSERT, SELECT ON customer_one_welcome_result TO authenticated;

CREATE TEMP TABLE customer_one_onboarding_result (
  business_id uuid NOT NULL,
  staff_id uuid NOT NULL
);

GRANT INSERT, SELECT ON customer_one_onboarding_result TO authenticated;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"45000000-0000-4000-8000-000000000001","role":"authenticated"}',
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
  v_channel_creator uuid;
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

  IF has_function_privilege('anon', 'public.create_business_and_owner(text,text,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous execution of owner onboarding RPC must remain revoked';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.create_business_and_owner(text,text,text,text)', 'EXECUTE') THEN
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

  SELECT id, created_by INTO v_channel_id, v_channel_creator
  FROM public.channels
  WHERE business_id = v_business_id
    AND name = 'general'
    AND type = 'public';

  IF v_channel_id IS NULL THEN
    RAISE EXCEPTION 'Customer One default public #general channel was not created';
  END IF;

  IF v_channel_creator IS DISTINCT FROM v_staff_id THEN
    RAISE EXCEPTION 'Customer One #general channel creator is not the new owner';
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
      AND is_active = false
  ) THEN
    RAISE EXCEPTION 'Nigeria VAT suggestion must remain inactive until the owner confirms tax setup';
  END IF;
END;
$assertions$;

-- Verify the verified owner welcome queue is server-derived and idempotent.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"45000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
INSERT INTO customer_one_welcome_result SELECT public.queue_owner_welcome_email();
INSERT INTO customer_one_welcome_result SELECT public.queue_owner_welcome_email();
RESET ROLE;

DO $welcome_assertions$
DECLARE v_event_id uuid; v_count integer;
BEGIN
  SELECT event_id INTO v_event_id FROM customer_one_welcome_result LIMIT 1;
  SELECT count(*) INTO v_count FROM customer_one_welcome_result;
  IF v_event_id IS NULL OR v_count <> 2 OR
     (SELECT count(DISTINCT event_id) FROM customer_one_welcome_result) <> 1 THEN
    RAISE EXCEPTION 'Customer One welcome queue must return one idempotent event';
  END IF;
  SELECT count(*) INTO v_count FROM public.email_events
   WHERE business_id = (SELECT business_id FROM customer_one_onboarding_result)
     AND user_id = '45000000-0000-4000-8000-000000000001'
     AND template = 'welcome'
     AND recipient = 'customer-one-onboarding@avenize.test'
     AND status = 'queued';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Expected one queued owner welcome event, got %', v_count; END IF;
  IF has_function_privilege('anon', 'public.queue_owner_welcome_email()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.queue_owner_welcome_email()', 'EXECUTE') THEN
    RAISE EXCEPTION 'Owner welcome queue grants are incorrectly scoped';
  END IF;
  IF has_function_privilege('anon', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Generic email queue must remain service_role-only';
  END IF;
END;
$welcome_assertions$;
-- A non-Nigerian organization must not inherit Nigeria VAT.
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
    'Customer One Non-Nigeria Tax Fixture', org.id, 'company',
    'GBP', 'GB', 'Europe/London', 'organization_default', 'en-GB'
  FROM org
  RETURNING id
)
INSERT INTO customer_one_non_ng_business (business_id)
SELECT id FROM business;

DO $non_ng_tax_assertions$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.tax_configurations tc
    WHERE tc.business_id = (SELECT business_id FROM customer_one_non_ng_business)
      AND tc.tax_type = 'vat'
      AND tc.name = 'Nigeria VAT'
      AND tc.is_active = true
  ) THEN
    RAISE EXCEPTION 'Nigeria VAT must not be seeded for a non-Nigerian business';
  END IF;
END;
$non_ng_tax_assertions$;


-- Owner authority must never be transferred through an invitation, even if a
-- legacy or manually inserted invite row contains role='owner'.
INSERT INTO auth.users (id, email)
VALUES ('45000000-0000-4000-8000-000000000002', 'owner-invitee@avenize.test')
ON CONFLICT (id) DO NOTHING;

UPDATE auth.users
SET email_confirmed_at = now()
WHERE id = '45000000-0000-4000-8000-000000000002';

INSERT INTO public.invites (
  business_id, email, role, member_kind, token, created_by, expires_at, used
)
SELECT
  business_id,
  'owner-invitee@avenize.test',
  'owner',
  'staff',
  repeat('b', 64),
  staff_id,
  now() + interval '1 day',
  false
FROM customer_one_onboarding_result;

-- The supported invite-creation RPC must reject owner as a requested role.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"45000000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);
DO $owner_invite_creation$
DECLARE v_business_id uuid;
BEGIN
  SELECT business_id INTO v_business_id FROM customer_one_onboarding_result;
  BEGIN
    PERFORM * FROM public.create_invite(
      'owner-invite-create@avenize.test',
      'owner',
      'staff',
      v_business_id,
      7
    );
    RAISE EXCEPTION 'Owner role was unexpectedly accepted by create_invite';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Invalid role%' THEN RAISE; END IF;
  END;
END;
$owner_invite_creation$;
RESET ROLE;

-- Acceptance must independently reject a forged/legacy owner-role row.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"45000000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);
DO $owner_invite_acceptance$
BEGIN
  BEGIN
    PERFORM * FROM public.accept_invite(repeat('b', 64), 'Owner Invitee');
    RAISE EXCEPTION 'Owner role was unexpectedly granted through accept_invite';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%invitation role cannot be granted%' THEN RAISE; END IF;
  END;
END;
$owner_invite_acceptance$;
RESET ROLE;

DO $owner_invite_no_membership$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.staff
    WHERE user_id = '45000000-0000-4000-8000-000000000002'
  ) THEN
    RAISE EXCEPTION 'Rejected owner invitation must not create a staff membership';
  END IF;
END;
$owner_invite_no_membership$;

ROLLBACK;
