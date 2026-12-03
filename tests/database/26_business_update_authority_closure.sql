-- Business profile updates are management-only. Billing, subscription,
-- identity and hierarchy fields remain unavailable to authenticated clients.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email)
VALUES
  ('c2660000-0000-4000-8000-000000000001', 'business-owner@policy-test.invalid'),
  ('c2660000-0000-4000-8000-000000000002', 'business-staff@policy-test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name)
VALUES ('a2660000-0000-4000-8000-000000000001', 'Business Update Test Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id, base_currency)
VALUES (
  'b2660000-0000-4000-8000-000000000001',
  'Business Update Test',
  'a2660000-0000-4000-8000-000000000001',
  'NGN'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
VALUES
  ('d2660000-0000-4000-8000-000000000001', 'b2660000-0000-4000-8000-000000000001', 'c2660000-0000-4000-8000-000000000001', 'Business Owner', 'Business Owner', 'business-owner@policy-test.invalid', 'owner', 'owner', true, true),
  ('d2660000-0000-4000-8000-000000000002', 'b2660000-0000-4000-8000-000000000001', 'c2660000-0000-4000-8000-000000000002', 'Business Staff', 'Business Staff', 'business-staff@policy-test.invalid', 'staff', 'staff', true, true)
ON CONFLICT (id) DO NOTHING;

DO $catalog$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'businesses'
      AND policyname = 'businesses_own_update'
  ) THEN
    RAISE EXCEPTION 'Broad businesses_own_update policy still exists';
  END IF;

  IF NOT has_column_privilege('authenticated', 'public.businesses', 'name', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.businesses', 'base_currency', 'UPDATE') THEN
    RAISE EXCEPTION 'Authenticated management profile column grants are missing';
  END IF;

  IF has_column_privilege('authenticated', 'public.businesses', 'plan', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.businesses', 'subscription_tier', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.businesses', 'plan_expires_at', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.businesses', 'billing_cycle', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.businesses', 'id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.businesses', 'organization_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.businesses', 'parent_business_id', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.businesses', 'entity_type', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.businesses', 'created_at', 'UPDATE')
     OR has_column_privilege('authenticated', 'public.businesses', 'updated_at', 'UPDATE') THEN
    RAISE EXCEPTION 'Authenticated clients retain a protected business column UPDATE grant';
  END IF;
END;
$catalog$;

-- Ordinary staff can read their own business but cannot edit its profile.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"c2660000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);

DO $member$
DECLARE
  v_visible integer;
  v_updated integer;
BEGIN
  SELECT count(*) INTO v_visible
  FROM public.businesses
  WHERE id = 'b2660000-0000-4000-8000-000000000001';

  IF v_visible <> 1 THEN
    RAISE EXCEPTION 'Test precondition failed: member cannot read their own business';
  END IF;

  UPDATE public.businesses
  SET name = 'Unauthorized Member Edit'
  WHERE id = 'b2660000-0000-4000-8000-000000000001';
  GET DIAGNOSTICS v_updated = ROW_COUNT;

  IF v_updated <> 0 THEN
    RAISE EXCEPTION 'Ordinary staff member updated the business profile';
  END IF;
END;
$member$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"c2660000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

DO $owner$
DECLARE
  v_updated integer;
  v_rejected boolean := false;
BEGIN
  UPDATE public.businesses
  SET name = 'Business Owner Updated'
  WHERE id = 'b2660000-0000-4000-8000-000000000001';
  GET DIAGNOSTICS v_updated = ROW_COUNT;

  IF v_updated <> 1 THEN
    RAISE EXCEPTION 'Active owner could not update the business profile';
  END IF;

  UPDATE public.businesses
  SET base_currency = 'GBP'
  WHERE id = 'b2660000-0000-4000-8000-000000000001';
  GET DIAGNOSTICS v_updated = ROW_COUNT;

  IF v_updated <> 1 THEN
    RAISE EXCEPTION 'Active owner could not update the business currency';
  END IF;

  BEGIN
    UPDATE public.businesses
    SET plan = plan
    WHERE id = 'b2660000-0000-4000-8000-000000000001';
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;

  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Authenticated owner can mutate the server-managed business plan';
  END IF;
END;
$owner$;

RESET ROLE;

DO $postconditions$
DECLARE
  v_name text;
  v_currency text;
  v_plan text;
BEGIN
  SELECT name, base_currency, plan::text
    INTO v_name, v_currency, v_plan
  FROM public.businesses
  WHERE id = 'b2660000-0000-4000-8000-000000000001';

  IF v_name <> 'Business Owner Updated'
     OR v_currency <> 'GBP'
     OR v_plan <> 'free' THEN
    RAISE EXCEPTION 'Business update postconditions incorrect: name %, currency %, plan %', v_name, v_currency, v_plan;
  END IF;

  RAISE NOTICE 'PASS: business updates are management-only and server-managed plan fields are protected';
END;
$postconditions$;

ROLLBACK;
