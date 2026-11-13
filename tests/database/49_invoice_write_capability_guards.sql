-- Invoice write-capability regression suite.
-- Staff may view invoices, managers may create them, and only owner/admin
-- may record invoice payments. The checks run through authenticated RPC calls.
BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.invoice_assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.invoice_set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated, service_role;

CREATE TEMP TABLE invoice_service_fixture (invoice_id uuid NOT NULL);
GRANT SELECT, INSERT ON invoice_service_fixture TO authenticated, service_role;

INSERT INTO auth.users (id, email) VALUES
 ('a4900000-0000-0000-0000-000000000001','invoice-owner@cap.test'),
 ('a4900000-0000-0000-0000-000000000002','invoice-manager@cap.test'),
 ('a4900000-0000-0000-0000-000000000003','invoice-staff@cap.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name)
VALUES ('a4900000-0000-0000-0000-000000000010','Invoice Capability Test Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id)
VALUES ('a4900000-0000-0000-0000-000000000020','Invoice Capability Test Business','a4900000-0000-0000-0000-000000000010')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id,business_id,user_id,name,email,role,member_kind,is_active,active) VALUES
 ('a4900000-0000-0000-0000-000000000001','a4900000-0000-0000-0000-000000000020','a4900000-0000-0000-0000-000000000001','Invoice Owner','invoice-owner@cap.test','owner','owner',true,true),
 ('a4900000-0000-0000-0000-000000000002','a4900000-0000-0000-0000-000000000020','a4900000-0000-0000-0000-000000000002','Invoice Manager','invoice-manager@cap.test','manager','staff',true,true),
 ('a4900000-0000-0000-0000-000000000003','a4900000-0000-0000-0000-000000000020','a4900000-0000-0000-0000-000000000003','Invoice Staff','invoice-staff@cap.test','staff','staff',true,true)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
DO $test$
DECLARE
  v_result jsonb;
  v_invoice_id uuid;
  v_service_invoice_id uuid;
BEGIN
  PERFORM tests.invoice_set_user('a4900000-0000-0000-0000-000000000003');
  v_result := public.create_invoice(
    'Staff forbidden',
    '[{"description":"test","quantity":1,"unit_price":100}]'::jsonb,
    p_invoice_number => 'CAP-STAFF-001'
  );
  PERFORM tests.invoice_assert_true(
    COALESCE((v_result->>'ok')::boolean, false) = false,
    'staff cannot create an invoice through the SECURITY DEFINER RPC'
  );

  PERFORM tests.invoice_set_user('a4900000-0000-0000-0000-000000000002');
  v_result := public.create_invoice(
    'Manager allowed',
    '[{"description":"test","quantity":1,"unit_price":100}]'::jsonb,
    p_invoice_number => 'CAP-MANAGER-001'
  );
  PERFORM tests.invoice_assert_true(
    COALESCE((v_result->>'ok')::boolean, false),
    'manager retains invoice-create capability'
  );

  PERFORM tests.invoice_set_user('a4900000-0000-0000-0000-000000000001');
  v_result := public.create_invoice(
    'Owner payment fixture',
    '[{"description":"test","quantity":1,"unit_price":100}]'::jsonb,
    p_invoice_number => 'CAP-OWNER-001'
  );
  v_invoice_id := (v_result->>'invoice_id')::uuid;
  PERFORM tests.invoice_assert_true(
    v_invoice_id IS NOT NULL,
    'owner can create the invoice used for payment authorization tests'
  );

  PERFORM tests.invoice_set_user('a4900000-0000-0000-0000-000000000003');
  v_result := public.record_invoice_payment(v_invoice_id,25,'manual','CAP-STAFF-1');
  PERFORM tests.invoice_assert_true(
    COALESCE((v_result->>'ok')::boolean, false) = false,
    'staff cannot record invoice payment through the SECURITY DEFINER RPC'
  );

  PERFORM tests.invoice_set_user('a4900000-0000-0000-0000-000000000001');
  v_result := public.record_invoice_payment(v_invoice_id,25,'manual','CAP-OWNER-1');
  PERFORM tests.invoice_assert_true(
    COALESCE((v_result->>'ok')::boolean, false),
    'owner can record invoice payment'
  );

  v_result := public.create_invoice(
    'Paystack service settlement fixture',
    '[{"description":"test","quantity":1,"unit_price":100}]'::jsonb,
    p_invoice_number => 'CAP-PAYSTACK-001'
  );
  v_service_invoice_id := (v_result->>'invoice_id')::uuid;
  PERFORM tests.invoice_assert_true(
    v_service_invoice_id IS NOT NULL,
    'owner creates invoice for service-role settlement test'
  );
  INSERT INTO pg_temp.invoice_service_fixture(invoice_id) VALUES (v_service_invoice_id);
END;
$test$;

RESET ROLE;
INSERT INTO public.payment_transactions (
  business_id, provider, provider_reference, kind, amount_cents,
  currency, status, metadata
)
SELECT
  'a4900000-0000-0000-0000-000000000020',
  'paystack',
  'CAP-PAYSTACK-1',
  'invoice',
  2500,
  'NGN',
  'success',
  jsonb_build_object('invoice_id', invoice_id::text)
FROM pg_temp.invoice_service_fixture;

INSERT INTO public.payment_transactions (
  business_id, provider, provider_reference, kind, amount_cents,
  currency, status, metadata
)
SELECT
  'a4900000-0000-0000-0000-000000000020',
  'paystack',
  'CAP-PAYSTACK-OVERPAY',
  'invoice',
  100000,
  'NGN',
  'success',
  jsonb_build_object('invoice_id', invoice_id::text)
FROM pg_temp.invoice_service_fixture;

SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
DO $service_test$
DECLARE
  v_invoice_id uuid;
  v_first jsonb;
  v_second jsonb;
  v_paid numeric;
  v_count integer;
BEGIN
  SELECT invoice_id INTO v_invoice_id FROM pg_temp.invoice_service_fixture LIMIT 1;
  v_first := public.record_invoice_payment(
    v_invoice_id, 25, 'paystack', 'CAP-PAYSTACK-1',
    'a4900000-0000-0000-0000-000000000020'
  );
  v_second := public.record_invoice_payment(
    v_invoice_id, 25, 'paystack', 'CAP-PAYSTACK-1',
    'a4900000-0000-0000-0000-000000000020'
  );

  IF COALESCE((v_first->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: service-role invoice settlement failed: %', v_first;
  END IF;
  IF COALESCE((v_second->>'ok')::boolean, false) IS NOT TRUE
     OR COALESCE((v_second->>'idempotent')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: duplicate service-role settlement was not idempotent: %', v_second;
  END IF;

  SELECT amount_paid INTO v_paid FROM public.invoices WHERE id = v_invoice_id;
  SELECT COUNT(*) INTO v_count FROM public.payments
   WHERE invoice_id = v_invoice_id AND reference = 'CAP-PAYSTACK-1';
  IF v_paid <> 25 OR v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: duplicate settlement changed paid amount or created duplicate accounting rows (paid %, rows %)', v_paid, v_count;
  END IF;

  SELECT COUNT(*) INTO v_count FROM public.payments
   WHERE invoice_id = v_invoice_id
     AND reference = 'CAP-PAYSTACK-1'
     AND provider = 'paystack'
     AND provider_reference = 'CAP-PAYSTACK-1'
     AND idempotency_key = 'paystack:CAP-PAYSTACK-1'
     AND payment_type = 'invoice';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: provider accounting metadata missing from invoice settlement';
  END IF;

  v_second := public.record_invoice_payment(
    v_invoice_id, 1000, 'paystack', 'CAP-PAYSTACK-OVERPAY',
    'a4900000-0000-0000-0000-000000000020'
  );
  IF COALESCE((v_second->>'ok')::boolean, false) IS NOT TRUE
     AND (v_second->>'error') = 'PAYMENT_EXCEEDS_BALANCE' THEN
    NULL;
  ELSE
    RAISE EXCEPTION 'TEST FAIL: over-balance settlement was not rejected: %', v_second;
  END IF;

  SELECT amount_paid INTO v_paid FROM public.invoices WHERE id = v_invoice_id;
  SELECT COUNT(*) INTO v_count FROM public.payments
   WHERE invoice_id = v_invoice_id AND reference = 'CAP-PAYSTACK-OVERPAY';
  IF v_paid <> 25 OR v_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: rejected over-balance settlement mutated invoice/accounting state';
  END IF;
  RAISE NOTICE 'PASS: service-role settlement is atomic, idempotent, and over-balance safe';
END;
$service_test$;
RESET ROLE;
ROLLBACK;
