-- Atomic CRM conversion regression tests.
-- Run after a fresh migration replay:
--   psql -v ON_ERROR_STOP=1 -f tests/database/46_atomic_crm_conversions.sql
BEGIN;
CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.crm_assert(p_ok boolean, p_message text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_ok IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: %', p_message;
  END IF;
  RAISE NOTICE 'ok: %', p_message;
END;
$$;
CREATE OR REPLACE FUNCTION tests.crm_set_user(p_user uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user::text, 'role', 'authenticated')::text, false);
$$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixtures$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a4600000-0000-0000-0000-000000000001','crm-owner-a@test.invalid'),
    ('a4600000-0000-0000-0000-000000000002','crm-owner-b@test.invalid')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('a4600000-0000-0000-0000-000000000011','CRM Atomic Org A'),
    ('a4600000-0000-0000-0000-000000000012','CRM Atomic Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id, slug) VALUES
    ('a4600000-0000-0000-0000-000000000021','CRM Atomic A',
      'a4600000-0000-0000-0000-000000000011','crm-atomic-a'),
    ('a4600000-0000-0000-0000-000000000022','CRM Atomic B',
      'a4600000-0000-0000-0000-000000000012','crm-atomic-b')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff
    (id,business_id,user_id,name,email,role,member_kind,is_active,active)
  VALUES
    ('a4600000-0000-0000-0000-000000000031',
     'a4600000-0000-0000-0000-000000000021',
     'a4600000-0000-0000-0000-000000000001',
     'CRM Owner A','crm-owner-a@test.invalid','owner','owner',true,true),
    ('a4600000-0000-0000-0000-000000000032',
     'a4600000-0000-0000-0000-000000000022',
     'a4600000-0000-0000-0000-000000000002',
     'CRM Owner B','crm-owner-b@test.invalid','owner','owner',true,true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leads
    (id,business_id,full_name,email,company_name,phone,message,status)
  VALUES
    ('a4600000-0000-0000-0000-000000000041',
     'a4600000-0000-0000-0000-000000000021',
     'Atomic Lead','atomic-lead@test.invalid','Atomic Co','08000000001','Interested','new')
  ON CONFLICT (id) DO NOTHING;
END;
$fixtures$;

SET LOCAL ROLE authenticated;
SELECT tests.crm_set_user('a4600000-0000-0000-0000-000000000001');

-- A conversion returns one contact and marks the lead converted together.
SELECT public.convert_lead_to_contact(
  'a4600000-0000-0000-0000-000000000041',
  'a4600000-0000-0000-0000-000000000021'
);
SELECT tests.crm_assert(
  (SELECT status = 'converted' FROM public.leads
   WHERE id = 'a4600000-0000-0000-0000-000000000041'),
  'lead is marked converted');
SELECT tests.crm_assert(
  (SELECT count(*) = 1 FROM public.contacts
   WHERE lead_id = 'a4600000-0000-0000-0000-000000000041'
     AND business_id = 'a4600000-0000-0000-0000-000000000021'),
  'lead conversion creates exactly one linked contact');

-- Retrying after a lost client response is idempotent.
SELECT public.convert_lead_to_contact(
  'a4600000-0000-0000-0000-000000000041',
  'a4600000-0000-0000-0000-000000000021'
);
SELECT tests.crm_assert(
  (SELECT count(*) = 1 FROM public.contacts
   WHERE lead_id = 'a4600000-0000-0000-0000-000000000041'),
  'repeated conversion does not duplicate the contact');

-- Deal and contact are created in the same transaction and explicitly linked.
SELECT public.create_deal_with_contact(
  'a4600000-0000-0000-0000-000000000021',
  'Atomic Deal','New Buyer','new-buyer@test.invalid','08000000002',
  125000,'active',50,'Created from CRM regression test'
);
SELECT tests.crm_assert(
  (SELECT count(*) = 1 FROM public.deals d
   JOIN public.contacts c ON c.id = d.contact_id
   WHERE d.business_id = 'a4600000-0000-0000-0000-000000000021'
     AND d.title = 'Atomic Deal'
     AND c.email = 'new-buyer@test.invalid'),
  'created deal has a persisted same-business contact_id');

-- A failure after contact creation must roll back the contact too.
DO $rollback$
DECLARE
  v_error boolean := false;
BEGIN
  BEGIN
    PERFORM public.create_deal_with_contact(
      'a4600000-0000-0000-0000-000000000021',
      'Must Roll Back','Rollback Buyer','rollback-buyer@test.invalid',NULL,
      500,'not-a-valid-stage',50,NULL
    );
  EXCEPTION WHEN OTHERS THEN
    v_error := true;
  END;
  IF NOT v_error THEN
    RAISE EXCEPTION 'TEST FAIL: invalid stage unexpectedly succeeded';
  END IF;
END;
$rollback$;
SELECT tests.crm_assert(
  NOT EXISTS (SELECT 1 FROM public.contacts
    WHERE business_id = 'a4600000-0000-0000-0000-000000000021'
      AND email = 'rollback-buyer@test.invalid'),
  'failed deal insert rolls back its newly-created contact');

-- An inactive staff member must not retain access through either active flag.
RESET ROLE;
UPDATE public.staff SET active = false
WHERE user_id = 'a4600000-0000-0000-0000-000000000001';
SET LOCAL ROLE authenticated;
SELECT tests.crm_set_user('a4600000-0000-0000-0000-000000000001');
DO $inactive$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.convert_lead_to_contact(
      'a4600000-0000-0000-0000-000000000041',
      'a4600000-0000-0000-0000-000000000021'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: inactive staff retained conversion access';
  END IF;
END;
$inactive$;

-- Tenant B cannot invoke conversion against tenant A's records.
SELECT tests.crm_set_user('a4600000-0000-0000-0000-000000000002');
DO $tenant$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM public.convert_lead_to_contact(
      'a4600000-0000-0000-0000-000000000041',
      'a4600000-0000-0000-0000-000000000021'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: cross-business conversion was not denied';
  END IF;
END;
$tenant$;

RESET ROLE;
ROLLBACK;