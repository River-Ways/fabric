-- ===========================================================================
-- ANA-01: analytics writer actor binding, tenant boundary and metadata safety
-- ===========================================================================
-- Exercises the canonical RPC after
-- zzzzzzzzzzzz_secure_analytics_event_writer.sql.
--
-- Groups:
--   1. A real authenticated member can record an event for their own business.
--   2. A member cannot attribute an event to a different user.
--   3. A member cannot write to a sibling business.
--   4. Anonymous callers cannot execute the RPC.
--   5. Sensitive metadata keys (including nested keys) are rejected.
--   6. Oversized metadata is rejected.
--   7. Only the canonical text-category overload remains.
--
-- Negative controls: remove the p_user_id = auth.uid() check, remove the
-- active-business membership check, grant anon execute, or remove the
-- recursive metadata-key check. The corresponding group must fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/44_analytics_rpc_actor_tenant_guard.sql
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
DECLARE
  v_state text;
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

GRANT USAGE ON SCHEMA tests TO authenticated, anon;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated, anon;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a9000000-0000-0000-0000-00000000000a', 'ana-owner-a@t.test'),
    ('a9000000-0000-0000-0000-00000000000b', 'ana-owner-b@t.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('a9900000-0000-0000-0000-00000000000a', 'Analytics Org A'),
    ('a9900000-0000-0000-0000-00000000000b', 'Analytics Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a9111111-1111-1111-1111-111111111111', 'Analytics Biz A', 'a9900000-0000-0000-0000-00000000000a'),
    ('a9222222-2222-2222-2222-222222222222', 'Analytics Biz B', 'a9900000-0000-0000-0000-00000000000b')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a9000000-0000-0000-0000-00000000000a', 'a9111111-1111-1111-1111-111111111111', 'a9000000-0000-0000-0000-00000000000a', 'Analytics Owner A', 'ana-owner-a@t.test', 'owner', 'owner', true, true),
    ('a9000000-0000-0000-0000-00000000000b', 'a9222222-2222-2222-2222-222222222222', 'a9000000-0000-0000-0000-00000000000b', 'Analytics Owner B', 'ana-owner-b@t.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- The overload cleanup is part of the security contract.
SELECT tests.assert_true(
  (SELECT count(*) = 1 FROM pg_proc p
   JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'record_analytics_event'),
  'only the canonical analytics writer overload remains');

SELECT tests.assert_true(
  NOT has_function_privilege('anon',
    'public.record_analytics_event(uuid,uuid,text,text,text,text,text,jsonb,integer,text)',
    'EXECUTE'),
  'anonymous role cannot execute the analytics writer');

-- GROUP 1: legitimate event from the authenticated actor and their business.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9000000-0000-0000-0000-00000000000a');
SELECT public.record_analytics_event(
  'a9111111-1111-1111-1111-111111111111',
  'a9000000-0000-0000-0000-00000000000a',
  'ana_test_legitimate',
  'feature_usage',
  '/tests/analytics',
  'analytics_test',
  'legitimate',
  '{"source":"database-regression","queryLength":14}'::jsonb,
  12,
  'ana-test-session'
);
RESET ROLE;

SELECT tests.assert_true(
  (SELECT count(*) = 1 FROM public.analytics_events
   WHERE event_name = 'ana_test_legitimate'
     AND business_id = 'a9111111-1111-1111-1111-111111111111'
     AND user_id = 'a9000000-0000-0000-0000-00000000000a'),
  'authenticated member can record an event for their own business');

-- GROUP 2: the actor cannot spoof another user's identity inside their tenant.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9000000-0000-0000-0000-00000000000a');
SELECT tests.assert_raises($sql$
  SELECT public.record_analytics_event(
    'a9111111-1111-1111-1111-111111111111',
    'a9000000-0000-0000-0000-00000000000b',
    'ana_test_spoofed_actor', 'feature_usage', NULL, NULL, NULL, '{}'::jsonb, NULL, NULL)
$sql$, '42501', 'member cannot attribute analytics to another user');
RESET ROLE;

-- GROUP 3: a valid actor cannot submit an event to a sibling tenant.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9000000-0000-0000-0000-00000000000a');
SELECT tests.assert_raises($sql$
  SELECT public.record_analytics_event(
    'a9222222-2222-2222-2222-222222222222',
    'a9000000-0000-0000-0000-00000000000a',
    'ana_test_cross_tenant', 'feature_usage', NULL, NULL, NULL, '{}'::jsonb, NULL, NULL)
$sql$, '42501', 'member cannot write analytics to a sibling business');
RESET ROLE;

-- GROUP 4: anonymous execution is denied even if a JWT-like subject is supplied.
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims',
  '{"sub":"a9000000-0000-0000-0000-00000000000a","role":"anon"}', false);
SELECT tests.assert_raises($sql$
  SELECT public.record_analytics_event(
    'a9111111-1111-1111-1111-111111111111',
    'a9000000-0000-0000-0000-00000000000a',
    'ana_test_anonymous', 'feature_usage', NULL, NULL, NULL, '{}'::jsonb, NULL, NULL)
$sql$, '42501', 'anonymous caller cannot execute analytics writer');
RESET ROLE;

-- GROUP 5: sensitive keys are rejected recursively.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9000000-0000-0000-0000-00000000000a');
SELECT tests.assert_raises($sql$
  SELECT public.record_analytics_event(
    'a9111111-1111-1111-1111-111111111111',
    'a9000000-0000-0000-0000-00000000000a',
    'ana_test_sensitive', 'feature_usage', NULL, NULL, NULL,
    '{"customer":{"email":"private@example.test"}}'::jsonb, NULL, NULL)
$sql$, '22023', 'nested sensitive metadata keys are rejected');

SELECT tests.assert_raises($sql$
  SELECT public.record_analytics_event(
    'a9111111-1111-1111-1111-111111111111',
    'a9000000-0000-0000-0000-00000000000a',
    'ana_test_raw_query', 'feature_usage', NULL, NULL, NULL,
    '{"query":"private customer search"}'::jsonb, NULL, NULL)
$sql$, '22023', 'raw search-query metadata is rejected');

SELECT tests.assert_raises($sql$
  SELECT public.record_analytics_event(
    'a9111111-1111-1111-1111-111111111111',
    'a9000000-0000-0000-0000-00000000000a',
    'ana_test_email_value', 'feature_usage', NULL, NULL, NULL,
    '{"safe_label":"contact private@example.test"}'::jsonb, NULL, NULL)
$sql$, '22023', 'email-like values are rejected even under a generic key');
RESET ROLE;

-- GROUP 6: metadata payload size is bounded.
SET LOCAL ROLE authenticated;
SELECT tests.set_user('a9000000-0000-0000-0000-00000000000a');
SELECT tests.assert_raises($sql$
  SELECT public.record_analytics_event(
    'a9111111-1111-1111-1111-111111111111',
    'a9000000-0000-0000-0000-00000000000a',
    'ana_test_oversized', 'feature_usage', NULL, NULL, NULL,
    jsonb_build_object('large_value', repeat('x', 9000)), NULL, NULL)
$sql$, '22023', 'oversized analytics metadata is rejected');
RESET ROLE;

SELECT tests.assert_true(
  (SELECT count(*) = 0 FROM public.analytics_events
   WHERE event_name IN ('ana_test_spoofed_actor','ana_test_cross_tenant','ana_test_anonymous',
                        'ana_test_sensitive','ana_test_oversized')),
  'all rejected analytics attempts leave no persisted rows');

ROLLBACK;
