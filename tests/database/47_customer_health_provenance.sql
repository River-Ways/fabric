-- ===========================================================================
-- CS-01: customer-success health assessment provenance
-- ===========================================================================
--   1. New account health defaults to unknown, not an invented score.
--   2. Manual assessments require a valid score, status, rationale, timestamp
--      and active same-business staff assessor.
--   3. Invalid manual assessments and caller-created legacy labels are refused.
--   4. A valid manual assessment persists its provenance.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/47_customer_health_provenance.sql
-- ===========================================================================

BEGIN;
CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_raises(p_stmt text, p_expected_state text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_state text;
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE;
    IF v_state = p_expected_state THEN
      RAISE NOTICE 'ok (SQLSTATE %): %', v_state, p_description;
      RETURN;
    END IF;
    RAISE EXCEPTION 'TEST FAIL: % -- expected SQLSTATE %, got %', p_description, p_expected_state, v_state;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement unexpectedly succeeded', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a9300000-0000-0000-0000-00000000000a', 'health-owner-a@t.test'),
    ('a9300000-0000-0000-0000-00000000000b', 'health-owner-b@t.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('a9930000-0000-0000-0000-00000000000a', 'Health Org A'),
    ('a9930000-0000-0000-0000-00000000000b', 'Health Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a9130000-1111-1111-1111-111111111111', 'Health Biz A', 'a9930000-0000-0000-0000-00000000000a'),
    ('a9230000-2222-2222-2222-222222222222', 'Health Biz B', 'a9930000-0000-0000-0000-00000000000b')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a9300000-0000-0000-0000-00000000000a', 'a9130000-1111-1111-1111-111111111111', 'a9300000-0000-0000-0000-00000000000a', 'Health Owner A', 'health-owner-a@t.test', 'owner', 'owner', true, true),
    ('a9300000-0000-0000-0000-00000000000b', 'a9230000-2222-2222-2222-222222222222', 'a9300000-0000-0000-0000-00000000000b', 'Health Owner B', 'health-owner-b@t.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.contacts (id, business_id, name, email) VALUES
    ('a9300000-0000-0000-0000-00000000000c', 'a9130000-1111-1111-1111-111111111111', 'Health Customer A', 'health-customer-a@t.test'),
    ('a9300000-0000-0000-0000-00000000000d', 'a9130000-1111-1111-1111-111111111111', 'Health Customer B', 'health-customer-b@t.test'),
    ('a9300000-0000-0000-0000-00000000000e', 'a9130000-1111-1111-1111-111111111111', 'Health Customer C', 'health-customer-c@t.test')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9300000-0000-0000-0000-00000000000a');

INSERT INTO public.customer_success_accounts (id, business_id, contact_id, owner_id, lifecycle_stage)
VALUES (
  'a9300000-0000-0000-0000-00000000000f',
  'a9130000-1111-1111-1111-111111111111',
  'a9300000-0000-0000-0000-00000000000c',
  'a9300000-0000-0000-0000-00000000000a',
  'onboarding'
);

SELECT tests.assert_true(
  (SELECT health_score IS NULL
          AND health_status = 'not_assessed'
          AND health_assessment_source = 'not_assessed'
          AND health_assessed_at IS NULL
          AND health_assessed_by IS NULL
   FROM public.customer_success_accounts
   WHERE id = 'a9300000-0000-0000-0000-00000000000f'),
  'new customer-success account begins explicitly unassessed');

SELECT tests.assert_raises($sql$
  INSERT INTO public.customer_success_accounts (
    business_id, contact_id, health_score, health_status,
    health_assessment_source, health_assessed_at, health_assessed_by
  ) VALUES (
    'a9130000-1111-1111-1111-111111111111',
    'a9300000-0000-0000-0000-00000000000d',
    50, 'at_risk', 'manual', now(),
    'a9300000-0000-0000-0000-00000000000a'
  )
$sql$, '23514', 'manual health assessment without rationale is refused');

SELECT tests.assert_raises($sql$
  INSERT INTO public.customer_success_accounts (
    business_id, contact_id, health_score, health_status, health_assessment_source
  ) VALUES (
    'a9130000-1111-1111-1111-111111111111',
    'a9300000-0000-0000-0000-00000000000d',
    50, 'at_risk', 'legacy_unverified'
  )
$sql$, '23514', 'new records cannot masquerade as legacy unverified data');

SELECT tests.assert_raises($sql$
  INSERT INTO public.customer_success_accounts (
    business_id, contact_id, health_score, health_status,
    health_assessment_source, health_assessed_at, health_assessed_by, health_assessment_note
  ) VALUES (
    'a9130000-1111-1111-1111-111111111111',
    'a9300000-0000-0000-0000-00000000000e',
    101, 'healthy', 'manual', now(),
    'a9300000-0000-0000-0000-00000000000a', 'Invalid score test'
  )
$sql$, '23514', 'manual health score above 100 is refused');

UPDATE public.customer_success_accounts
SET health_score = 82,
    health_status = 'healthy',
    health_assessment_source = 'manual',
    health_assessed_at = '2000-01-01T00:00:00Z',
    health_assessed_by = 'a9300000-0000-0000-0000-00000000000b',
    health_assessment_note = 'Customer confirmed successful weekly workflow use.'
WHERE id = 'a9300000-0000-0000-0000-00000000000f';

RESET ROLE;

SELECT tests.assert_true(
  (SELECT health_score = 82
          AND health_status = 'healthy'
          AND health_assessment_source = 'manual'
          AND health_assessed_at > now() - interval '1 minute'
          AND health_assessed_by = 'a9300000-0000-0000-0000-00000000000a'
          AND health_assessment_note = 'Customer confirmed successful weekly workflow use.'
   FROM public.customer_success_accounts
   WHERE id = 'a9300000-0000-0000-0000-00000000000f'),
  'valid manual assessment stores score, reason, assessor and timestamp');

ROLLBACK;
