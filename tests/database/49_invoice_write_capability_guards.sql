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

SELECT tests.invoice_set_user('a4900000-0000-0000-0000-000000000003');
SELECT tests.invoice_assert_true(
  (public.create_invoice('Staff forbidden','[{"description":"test","quantity":1,"unit_price":100}]'::jsonb,p_invoice_number => 'CAP-STAFF-001')->>'ok')::boolean IS NOT TRUE,
  'staff cannot create an invoice through the SECURITY DEFINER RPC');

SELECT tests.invoice_set_user('a4900000-0000-0000-0000-000000000002');
SELECT tests.invoice_assert_true(
  (public.create_invoice('Manager allowed','[{"description":"test","quantity":1,"unit_price":100}]'::jsonb,p_invoice_number => 'CAP-MANAGER-001')->>'ok')::boolean,
  'manager retains invoice-create capability');

SELECT tests.invoice_set_user('a4900000-0000-0000-0000-000000000001');
CREATE TEMP TABLE invoice_capability_fixture AS
SELECT (public.create_invoice(
  'Owner payment fixture',
  '[{"description":"test","quantity":1,"unit_price":100}]'::jsonb,
  p_invoice_number => 'CAP-OWNER-001'
)->>'invoice_id')::uuid AS invoice_id;

SELECT tests.invoice_assert_true((SELECT invoice_id IS NOT NULL FROM invoice_capability_fixture),
  'owner can create the invoice used for payment authorization tests');

SELECT tests.invoice_set_user('a4900000-0000-0000-0000-000000000003');
SELECT tests.invoice_assert_true(
  (public.record_invoice_payment((SELECT invoice_id FROM invoice_capability_fixture),25,'manual','CAP-STAFF-1')->>'ok')::boolean IS NOT TRUE,
  'staff cannot record invoice payment through the SECURITY DEFINER RPC');

SELECT tests.invoice_set_user('a4900000-0000-0000-0000-000000000001');
SELECT tests.invoice_assert_true(
  (public.record_invoice_payment((SELECT invoice_id FROM invoice_capability_fixture),25,'manual','CAP-OWNER-1')->>'ok')::boolean,
  'owner can record invoice payment');

RESET ROLE;
ROLLBACK;
