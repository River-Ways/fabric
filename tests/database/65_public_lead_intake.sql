-- Public lead intake tenant-boundary regression.
--
-- Run after a fresh migration replay:
--   psql -v ON_ERROR_STOP=1 -f tests/database/45_public_lead_intake.sql
--
-- Covers public RPC routing, direct-write denial, active staff CSV/manual
-- insertion, cross-tenant rejection, and inactive-staff rejection.

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text,
    false
  );
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END;
$$;

CREATE OR REPLACE FUNCTION tests.assert_raises(
  p_stmt text,
  p_sqlstate text,
  p_description text
)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_state text;
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE;
    IF v_state <> p_sqlstate THEN
      RAISE EXCEPTION 'TEST FAIL: % -- expected SQLSTATE %, got %',
        p_description, p_sqlstate, v_state;
    END IF;
    RAISE NOTICE 'ok (raised %): %', v_state, p_description;
    RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement unexpectedly succeeded', p_description;
END;
$$;

GRANT USAGE ON SCHEMA tests TO anon, authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO anon, authenticated;

-- ---------------------------------------------------------------------------
-- Fixtures: two businesses, one active member and one inactive member.
-- ---------------------------------------------------------------------------
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('e1000000-0000-0000-0000-000000000001', 'owner-a@lead-intake.test'),
    ('e1000000-0000-0000-0000-000000000002', 'owner-b@lead-intake.test'),
    ('e1000000-0000-0000-0000-000000000003', 'inactive-a@lead-intake.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('eee10000-0000-0000-0000-000000000001', 'Lead Intake Org A'),
    ('fff10000-0000-0000-0000-000000000001', 'Lead Intake Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id, slug) VALUES
    ('e1111111-1111-1111-1111-111111111111', 'Lead Intake Business A',
      'eee10000-0000-0000-0000-000000000001', 'lead-intake-a'),
    ('f1111111-1111-1111-1111-111111111111', 'Lead Intake Business B',
      'fff10000-0000-0000-0000-000000000001', 'lead-intake-b')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff
    (id, business_id, user_id, name, full_name, email, role, member_kind, is_active, active)
  VALUES
    ('e1000000-0000-0000-0000-000000000001',
      'e1111111-1111-1111-1111-111111111111',
      'e1000000-0000-0000-0000-000000000001',
      'Lead Intake Owner A', 'Lead Intake Owner A', 'owner-a@lead-intake.test', 'owner', 'owner', true, true),
    ('e1000000-0000-0000-0000-000000000003',
      'e1111111-1111-1111-1111-111111111111',
      'e1000000-0000-0000-0000-000000000003',
      'Lead Intake Inactive A', 'Lead Intake Inactive A', 'inactive-a@lead-intake.test', 'staff', 'staff', false, false),
    ('f1000000-0000-0000-0000-000000000002',
      'f1111111-1111-1111-1111-111111111111',
      'e1000000-0000-0000-0000-000000000002',
      'Lead Intake Owner B', 'Lead Intake Owner B', 'owner-b@lead-intake.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END;
$fixture$;

-- ---------------------------------------------------------------------------
-- GROUP 1: the anonymous role has no direct INSERT path or permissive policy.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  NOT has_table_privilege('anon', 'public.leads', 'INSERT'),
  'anon has no direct INSERT privilege on leads');

SELECT tests.assert_true(
  NOT EXISTS (
    SELECT 1
    FROM pg_catalog.pg_policy AS p
    WHERE p.polrelid = 'public.leads'::regclass
      AND p.polpermissive
      AND p.polcmd IN ('a', '*')
      AND (
        0::oid = ANY(p.polroles)
        OR (SELECT oid FROM pg_catalog.pg_roles WHERE rolname = 'anon') = ANY(p.polroles)
      )
  ),
  'no permissive INSERT/ALL policy applies to anon');

SELECT tests.assert_true(
  has_function_privilege(
    'anon',
    'public.submit_public_lead(text,text,text,text,text,text,text,text,text)',
    'EXECUTE'
  ),
  'anon can execute the public intake RPC');

SELECT tests.assert_true(
  NOT has_function_privilege(
    'anon',
    'public.can_create_lead_for_business(uuid)',
    'EXECUTE'
  ),
  'anon cannot execute the staff-membership helper');

SELECT tests.assert_true(
  (SELECT prosecdef
       AND proconfig @> ARRAY['search_path=pg_catalog, pg_temp']
     FROM pg_catalog.pg_proc
    WHERE oid = 'public.submit_public_lead(text,text,text,text,text,text,text,text,text)'::regprocedure),
  'public intake RPC is SECURITY DEFINER with a hardened search_path');

SELECT tests.assert_true(
  NOT has_function_privilege(
    'authenticated',
    'public.submit_public_lead(text,text,text,text,text,text,text,text,text)',
    'EXECUTE'
  ),
  'authenticated users cannot execute the anonymous public intake RPC');

SELECT tests.assert_true(
  position('auth.uid() IS NOT NULL' IN pg_get_functiondef(
    'public.submit_public_lead(text,text,text,text,text,text,text,text,text)'::regprocedure
  )) > 0,
  'public intake RPC explicitly rejects authenticated sessions');

-- ---------------------------------------------------------------------------
-- GROUP 2: public RPC routes by slug and rejects invalid submissions.
-- ---------------------------------------------------------------------------
-- Existing internal CRM entries must not consume the public-form rate budget.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000001');
INSERT INTO public.leads (business_id, full_name, email, source, metadata)
VALUES ('e1111111-1111-1111-1111-111111111111',
  'Staff Imported Repeat', 'repeat@example.test', 'manual', '{}'::jsonb);
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000002');
INSERT INTO public.leads (business_id, full_name, email, source, metadata)
VALUES ('f1111111-1111-1111-1111-111111111111',
  'Staff Imported B', 'imported-business@example.test', 'manual', '{}'::jsonb);
RESET ROLE;

-- Clear the previous authenticated JWT claims before exercising the anon API.
SELECT set_config('request.jwt.claims', '{"role":"anon"}', false);
SET LOCAL ROLE anon;

SELECT tests.assert_raises(
  $$INSERT INTO public.leads (business_id, full_name, email)
    VALUES ('f1111111-1111-1111-1111-111111111111', 'Spoofed', 'spoof@example.test')$$,
  '42501',
  'anonymous direct INSERT is denied');

SELECT public.submit_public_lead(
  'lead-intake-a', 'Public Lead A', 'public-a@example.test',
  'Example A', '08000000000', 'Interested', 'crm', 'website', 'https://example.test'
);

SELECT tests.assert_raises(
  $$SELECT public.submit_public_lead('not-a-business', 'Unknown', 'unknown@example.test')$$,
  'P0002',
  'unknown business slug is rejected');

SELECT tests.assert_raises(
  $$SELECT public.submit_public_lead('', 'Empty Slug', 'empty@example.test')$$,
  '22023',
  'empty business slug is rejected');

SELECT tests.assert_raises(
  $$SELECT public.submit_public_lead('lead-intake-a', 'Bad Email', 'not-an-email')$$,
  '22023',
  'invalid email is rejected');

-- Exactly three submissions for one email are accepted in the rolling hour.
SELECT public.submit_public_lead('lead-intake-a', 'Repeat Lead', 'repeat@example.test');
SELECT public.submit_public_lead('lead-intake-a', 'Repeat Lead', 'repeat@example.test');
SELECT public.submit_public_lead('lead-intake-a', 'Repeat Lead', 'repeat@example.test');
SELECT tests.assert_raises(
  $stmt$SELECT public.submit_public_lead('lead-intake-a', 'Repeat Lead', 'repeat@example.test')$stmt$,
  'P0001',
  'fourth submission for the same email is rate limited');

-- The per-business ceiling is independent of the per-email ceiling.
DO $flood$
BEGIN
  FOR i IN 1..100 LOOP
    PERFORM public.submit_public_lead(
      'lead-intake-b',
      'Flood Lead ' || i,
      'flood-' || i || '@example.test'
    );
  END LOOP;
END
$flood$;

SELECT tests.assert_raises(
  $stmt$SELECT public.submit_public_lead('lead-intake-b', 'Flood Lead 101', 'flood-101@example.test')$stmt$,
  'P0001',
  '101st submission for a business in one hour is rate limited');

RESET ROLE;

SELECT tests.assert_true(
  (SELECT count(*) = 1 FROM public.leads
    WHERE business_id = 'e1111111-1111-1111-1111-111111111111'
      AND email = 'public-a@example.test'),
  'public form lead is stored under the slug-selected business');

SELECT tests.assert_true(
  (SELECT count(*) = 3 FROM public.leads
    WHERE business_id = 'e1111111-1111-1111-1111-111111111111'
      AND email = 'repeat@example.test'
      AND metadata->>'intake_method' = 'public_form'),
  'rate limit allows three submissions and rejects the fourth');

SELECT tests.assert_true(
  (SELECT count(*) = 100 FROM public.leads
    WHERE business_id = 'f1111111-1111-1111-1111-111111111111'
      AND email LIKE 'flood-%@example.test'
      AND metadata->>'intake_method' = 'public_form'),
  'business-wide limit allows 100 submissions and rejects the 101st');

-- ---------------------------------------------------------------------------
-- GROUP 3: authenticated staff keep the internal CSV/manual insert workflow.
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000001');

INSERT INTO public.leads (business_id, full_name, email, source)
VALUES
  ('e1111111-1111-1111-1111-111111111111', 'CSV Lead A', 'csv-a@example.test', 'other'),
  ('e1111111-1111-1111-1111-111111111111', 'Manual Lead A', 'manual-a@example.test', 'manual');

SELECT tests.assert_raises(
  $$INSERT INTO public.leads (business_id, full_name, email)
    VALUES ('f1111111-1111-1111-1111-111111111111', 'Cross Tenant', 'cross@example.test')$$,
  '42501',
  'staff cannot insert a lead into another business');

RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('e1000000-0000-0000-0000-000000000003');

SELECT tests.assert_raises(
  $$INSERT INTO public.leads (business_id, full_name, email)
    VALUES ('e1111111-1111-1111-1111-111111111111', 'Inactive Staff', 'inactive@example.test')$$,
  '42501',
  'deactivated staff cannot insert leads');

RESET ROLE;

SELECT tests.assert_true(
  (SELECT count(*) = 2 FROM public.leads
    WHERE business_id = 'e1111111-1111-1111-1111-111111111111'
      AND email IN ('csv-a@example.test', 'manual-a@example.test')),
  'authenticated internal CSV/manual insertion remains available');

ROLLBACK;
