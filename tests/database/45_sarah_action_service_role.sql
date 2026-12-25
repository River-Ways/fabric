-- Sarah action lifecycle service-role boundary.
-- Browser JWTs may approve/reject runs, but may not create, claim or forge
-- completion evidence. The Edge Functions authenticate the actor and invoke
-- these lifecycle RPCs with the service-role key; the database rechecks actor
-- membership and requester identity.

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

CREATE OR REPLACE FUNCTION tests.assert_call_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- call was NOT denied', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_call_ok(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE p_stmt;
  RAISE NOTICE 'ok (allowed): %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated, service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated, service_role;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('f1000000-0000-0000-0000-000000000001', 'sarah-owner-a@test.invalid'),
    ('f1000000-0000-0000-0000-000000000002', 'sarah-owner-b@test.invalid')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('f1100000-0000-0000-0000-000000000001', 'Sarah Org A'),
    ('f1100000-0000-0000-0000-000000000002', 'Sarah Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('f1111111-1111-1111-1111-111111111111', 'Sarah Business A', 'f1100000-0000-0000-0000-000000000001'),
    ('f2222222-2222-2222-2222-222222222222', 'Sarah Business B', 'f1100000-0000-0000-0000-000000000002')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('f1000000-0000-0000-0000-000000000001', 'f1111111-1111-1111-1111-111111111111', 'f1000000-0000-0000-0000-000000000001', 'Sarah Owner A', 'sarah-owner-a@test.invalid', 'owner', 'owner', true, true),
    ('f1000000-0000-0000-0000-000000000002', 'f2222222-2222-2222-2222-222222222222', 'f1000000-0000-0000-0000-000000000002', 'Sarah Owner B', 'sarah-owner-b@test.invalid', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

CREATE TEMP TABLE sarah_test_runs(run_id uuid) ON COMMIT DROP;
GRANT SELECT, INSERT ON sarah_test_runs TO service_role;

-- GROUP 1: authenticated callers have no EXECUTE on lifecycle RPCs.
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.create_sarah_action_run(uuid,uuid,text,text,text,jsonb,text,boolean)', 'EXECUTE'),
  'authenticated cannot create Sarah action runs directly');
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.claim_sarah_action(uuid,uuid,jsonb)', 'EXECUTE'),
  'authenticated cannot claim Sarah action runs directly');
SELECT tests.assert_true(
  NOT has_function_privilege('authenticated', 'public.complete_sarah_action(uuid,uuid,text,jsonb,text)', 'EXECUTE'),
  'authenticated cannot forge Sarah completion evidence');
SELECT tests.assert_true(
  has_function_privilege('service_role', 'public.create_sarah_action_run(uuid,uuid,text,text,text,jsonb,text,boolean)', 'EXECUTE'),
  'service_role retains Sarah action creation');
SELECT tests.assert_true(
  has_function_privilege('service_role', 'public.claim_sarah_action(uuid,uuid,jsonb)', 'EXECUTE'),
  'service_role retains Sarah action claiming');
SELECT tests.assert_true(
  has_function_privilege('service_role', 'public.complete_sarah_action(uuid,uuid,text,jsonb,text)', 'EXECUTE'),
  'service_role retains Sarah action completion');
SELECT tests.assert_true(
  to_regprocedure('public.create_sarah_action_run(uuid,text,text,text,jsonb,text,boolean)') IS NULL,
  'legacy browser-callable create signature is removed');

SET LOCAL ROLE authenticated;
SELECT tests.set_user('f1000000-0000-0000-0000-000000000001');
SELECT tests.assert_call_denied(
  $$SELECT public.create_sarah_action_run(
    'f1111111-1111-1111-1111-111111111111',
    'f1000000-0000-0000-0000-000000000001',
    'Create a task',
    'act',
    'create_task',
    '{"type":"create_task","title":"Direct browser attempt"}'::jsonb,
    'low',
    false
  )$$,
  'authenticated member cannot create a Sarah action run'
);
RESET ROLE;

-- GROUP 2: service role creates the run, but the database binds it to the
-- supplied requester and business. A member from another business cannot claim.
SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', false);
INSERT INTO sarah_test_runs(run_id)
SELECT public.create_sarah_action_run(
  'f1111111-1111-1111-1111-111111111111',
  'f1000000-0000-0000-0000-000000000001',
  'Create a task',
  'act',
  'create_task',
  '{"type":"create_task","title":"Sarah service-role test"}'::jsonb,
  'low',
  false
);

SELECT tests.assert_call_denied(
  format(
    'SELECT public.claim_sarah_action(%L::uuid,%L::uuid,%L::jsonb)',
    (SELECT run_id FROM sarah_test_runs),
    'f1000000-0000-0000-0000-000000000002',
    '{"type":"create_task","title":"Sarah service-role test"}'
  ),
  'business B user cannot claim business A action even through service-role boundary'
);

SELECT tests.assert_call_ok(
  format(
    'SELECT public.claim_sarah_action(%L::uuid,%L::uuid,%L::jsonb)',
    (SELECT run_id FROM sarah_test_runs),
    'f1000000-0000-0000-0000-000000000001',
    '{"type":"create_task","title":"Sarah service-role test"}'
  ),
  'requester in business A can claim the action through service role'
);

SELECT tests.assert_call_ok(
  format(
    'SELECT public.complete_sarah_action(%L::uuid,%L::uuid,%L,%L::jsonb,NULL)',
    (SELECT run_id FROM sarah_test_runs),
    'f1000000-0000-0000-0000-000000000001',
    'verified',
    '[{"kind":"database_record","summary":"test evidence"}]'
  ),
  'requester in business A can complete the action through service role'
);

SELECT tests.assert_true(
  (SELECT status = 'verified' FROM public.sarah_action_runs WHERE id = (SELECT run_id FROM sarah_test_runs)),
  'verified status is persisted only after service-role completion'
);

RESET ROLE;
ROLLBACK;
