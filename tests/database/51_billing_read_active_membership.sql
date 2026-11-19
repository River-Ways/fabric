-- Regression: deactivated staff must not read subscription, payment, or
-- subscription-invoice records. Run only in the disposable CI database.

BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('e5100000-0000-4000-8000-000000000001', 'Billing Access Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id)
VALUES ('e5100000-0000-4000-8000-000000000002', 'Billing Access Business', 'e5100000-0000-4000-8000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
  ('e5100000-0000-4000-8000-000000000003', 'billing.active@probe.test', '{"full_name":"Billing Active"}'::jsonb),
  ('e5100000-0000-4000-8000-000000000004', 'billing.inactive@probe.test', '{"full_name":"Billing Inactive"}'::jsonb)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active
) VALUES
  ('e5100000-0000-4000-8000-000000000005',
   'e5100000-0000-4000-8000-000000000002',
   'e5100000-0000-4000-8000-000000000003',
   'Billing Active', 'Billing Active', 'billing.active@probe.test', 'staff', 'staff', true, true),
  ('e5100000-0000-4000-8000-000000000006',
   'e5100000-0000-4000-8000-000000000002',
   'e5100000-0000-4000-8000-000000000004',
   'Billing Inactive', 'Billing Inactive', 'billing.inactive@probe.test', 'staff', 'staff', false, false)
ON CONFLICT (id) DO NOTHING;

DO $policies$
DECLARE
  v_count integer;
  v_definition text;
BEGIN
  SELECT count(*) INTO v_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename IN ('business_subscriptions', 'subscription_payments', 'subscription_invoices')
    AND policyname IN (
      'business_subscriptions_select_active_members',
      'subscription_payments_select_active_members',
      'subscription_invoices_select_active_members'
    )
    AND qual LIKE '%get_current_staff%';

  IF v_count <> 3 THEN
    RAISE EXCEPTION 'TEST FAIL: billing read policies do not all use active membership';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND policyname IN (
        'Staff can read own business subscriptions',
        'Staff can read own subscription payments',
        'Staff can read own invoices'
      )
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: stale inactive-member billing policies remain';
  END IF;

  SELECT pg_get_functiondef('public.get_business_subscription(uuid)'::regprocedure)
    INTO v_definition;
  IF position('get_current_staff' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: subscription RPC does not use active membership';
  END IF;
END
$policies$;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"e5100000-0000-4000-8000-000000000004","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
DO $inactive$
BEGIN
  BEGIN
    PERFORM public.get_business_subscription('e5100000-0000-4000-8000-000000000002');
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'PASS: inactive staff cannot read subscription data';
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: inactive staff read subscription data';
END
$inactive$;
RESET ROLE;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"e5100000-0000-4000-8000-000000000003","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;
DO $active$
DECLARE
  v_subscription public.business_subscriptions%ROWTYPE;
BEGIN
  v_subscription := public.get_business_subscription('e5100000-0000-4000-8000-000000000002');
  RAISE NOTICE 'PASS: active staff can use the subscription lookup';
END
$active$;
RESET ROLE;

ROLLBACK;
