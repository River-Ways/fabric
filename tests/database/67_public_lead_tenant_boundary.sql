-- Public lead capture tenant boundary.
-- Anonymous marketing capture may create platform leads only (business_id NULL).
-- Authenticated CRM members may create leads only in their own business.
-- This is a negative-control test: a regression to WITH CHECK (TRUE) must fail.
\set ON_ERROR_STOP on

BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('ab100000-0000-0000-0000-000000000001', 'lead-owner-a@example.test'),
  ('ab100000-0000-0000-0000-000000000002', 'lead-owner-b@example.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('ab200000-0000-0000-0000-000000000001', 'Lead boundary org A'),
  ('ab200000-0000-0000-0000-000000000002', 'Lead boundary org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('ab300000-0000-0000-0000-000000000001', 'Lead boundary business A', 'ab200000-0000-0000-0000-000000000001'),
  ('ab300000-0000-0000-0000-000000000002', 'Lead boundary business B', 'ab200000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (business_id, user_id, email, name, full_name, role)
VALUES
  ('ab300000-0000-0000-0000-000000000001', 'ab100000-0000-0000-0000-000000000001', 'lead-owner-a@example.test', 'Owner A', 'Lead Owner A', 'owner'),
  ('ab300000-0000-0000-0000-000000000002', 'ab100000-0000-0000-0000-000000000002', 'lead-owner-b@example.test', 'Owner B', 'Lead Owner B', 'owner')
ON CONFLICT DO NOTHING;

-- Privilege contract: anon can INSERT only; authenticated retains CRM CRUD.
DO $privileges$
BEGIN
  IF NOT has_table_privilege('anon', 'public.leads', 'INSERT') THEN
    RAISE EXCEPTION 'FAIL: anon lost INSERT needed by the public lead form';
  END IF;
  IF has_table_privilege('anon', 'public.leads', 'SELECT')
     OR has_table_privilege('anon', 'public.leads', 'UPDATE')
     OR has_table_privilege('anon', 'public.leads', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: anon has read/update/delete privilege on leads';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.leads', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.leads', 'INSERT')
     OR NOT has_table_privilege('authenticated', 'public.leads', 'UPDATE')
     OR NOT has_table_privilege('authenticated', 'public.leads', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: authenticated CRM lead CRUD privileges were not preserved';
  END IF;
  IF NOT has_table_privilege('service_role', 'public.leads', 'INSERT')
     OR NOT has_table_privilege('service_role', 'public.leads', 'UPDATE')
     OR NOT has_table_privilege('service_role', 'public.leads', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: service_role lead writer privileges were not preserved';
  END IF;
  RAISE NOTICE 'PASS: anon INSERT-only; authenticated retains CRM CRUD';
END
$privileges$;

-- Anonymous visitor: platform lead succeeds.
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '', false);

INSERT INTO public.leads (full_name, email, business_id, source)
VALUES ('Anonymous Platform Lead', 'anonymous-platform@example.test', NULL, 'website');

-- Anonymous visitor must not be able to write into either customer tenant.
DO $anon$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    INSERT INTO public.leads (full_name, email, business_id, source)
    VALUES ('Spoofed Tenant Lead', 'spoofed-tenant@example.test',
      'ab300000-0000-0000-0000-000000000001', 'website');
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: anonymous visitor injected a lead into a customer business';
  END IF;
  RAISE NOTICE 'PASS: anonymous visitor can create platform leads but cannot target a tenant';
END
$anon$;

RESET ROLE;

-- Authenticated member: own-tenant insert succeeds; cross-tenant insert fails.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"ab100000-0000-0000-0000-000000000001","role":"authenticated"}',
  false
);

INSERT INTO public.leads (full_name, email, business_id, source)
VALUES ('Owner A Lead', 'owner-a-lead@example.test',
  'ab300000-0000-0000-0000-000000000001', 'crm');

DO $member$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    INSERT INTO public.leads (full_name, email, business_id, source)
    VALUES ('Owner A Spoofed Lead', 'owner-a-spoofed@example.test',
      'ab300000-0000-0000-0000-000000000002', 'crm');
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: authenticated member injected a lead into another business';
  END IF;
  RAISE NOTICE 'PASS: authenticated member can create own-tenant leads only';
END
$member$;

RESET ROLE;

-- Read-back as test DB owner confirms accepted rows and rejected rows.
DO $verify$
DECLARE
  v_platform integer;
  v_own integer;
  v_spoofed integer;
BEGIN
  SELECT count(*) INTO v_platform FROM public.leads
    WHERE email = 'anonymous-platform@example.test' AND business_id IS NULL;
  SELECT count(*) INTO v_own FROM public.leads
    WHERE email = 'owner-a-lead@example.test'
      AND business_id = 'ab300000-0000-0000-0000-000000000001';
  SELECT count(*) INTO v_spoofed FROM public.leads
    WHERE email IN ('spoofed-tenant@example.test', 'owner-a-spoofed@example.test');
  IF v_platform <> 1 OR v_own <> 1 OR v_spoofed <> 0 THEN
    RAISE EXCEPTION 'FAIL: lead tenant boundary read-back platform=%, own=%, spoofed=%',
      v_platform, v_own, v_spoofed;
  END IF;
  RAISE NOTICE 'PASS: lead tenant boundary persisted exactly the permitted rows';
END
$verify$;

ROLLBACK;
