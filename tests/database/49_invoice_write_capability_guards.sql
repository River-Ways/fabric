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
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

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
END;
$test$;
RESET ROLE;
ROLLBACK;
