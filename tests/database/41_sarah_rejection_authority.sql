-- Regression: rejection authority must match Sarah approval risk tiers.
BEGIN;

DO $search_path_contract$
DECLARE
  v_config text[];
BEGIN
  SELECT proconfig INTO v_config
  FROM pg_proc
  WHERE oid = 'public.reject_sarah_action(uuid,text)'::regprocedure;

  IF NOT ('search_path=public, pg_temp' = ANY(COALESCE(v_config, ARRAY[]::text[]))) THEN
    RAISE EXCEPTION 'TEST FAIL: reject_sarah_action must pin public before pg_temp';
  END IF;
END;
$search_path_contract$;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_sarah_user(p_user_uuid UUID)
RETURNS VOID LANGUAGE sql AS $$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text,
    false
  );
$$;

CREATE OR REPLACE FUNCTION tests.assert_sarah_reject_denied(p_run_id UUID, p_description TEXT)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    PERFORM * FROM public.reject_sarah_action(p_run_id, 'security regression test');
    RAISE EXCEPTION 'TEST FAIL: %', p_description;
  EXCEPTION
    WHEN raise_exception THEN
      IF SQLERRM LIKE 'TEST FAIL:%' THEN
        RAISE;
      END IF;
      RAISE NOTICE 'ok (denied): %', p_description;
  END;
END;
$$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('c1000000-0000-4000-8000-000000000001', 'sarah-owner@test.invalid'),
    ('c1000000-0000-4000-8000-000000000002', 'sarah-manager@test.invalid'),
    ('c1000000-0000-4000-8000-000000000003', 'sarah-staff@test.invalid'),
    ('c1000000-0000-4000-8000-000000000004', 'sarah-requester@test.invalid'),
    ('c1000000-0000-4000-8000-000000000005', 'sarah-outsider@test.invalid')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('c2000000-0000-4000-8000-000000000001', 'Sarah authorization test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('c3000000-0000-4000-8000-000000000001', 'Sarah authorization business',
     'c2000000-0000-4000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff
    (id, business_id, user_id, name, email, role, member_kind, is_active, active)
  VALUES
    ('c4000000-0000-4000-8000-000000000001',
     'c3000000-0000-4000-8000-000000000001',
     'c1000000-0000-4000-8000-000000000001', 'Sarah Owner',
     'sarah-owner@test.invalid', 'owner', 'owner', TRUE, TRUE),
    ('c4000000-0000-4000-8000-000000000002',
     'c3000000-0000-4000-8000-000000000001',
     'c1000000-0000-4000-8000-000000000002', 'Sarah Manager',
     'sarah-manager@test.invalid', 'manager', 'staff', TRUE, TRUE),
    ('c4000000-0000-4000-8000-000000000003',
     'c3000000-0000-4000-8000-000000000001',
     'c1000000-0000-4000-8000-000000000003', 'Sarah Staff',
     'sarah-staff@test.invalid', 'staff', 'staff', TRUE, TRUE),
    ('c4000000-0000-4000-8000-000000000004',
     'c3000000-0000-4000-8000-000000000001',
     'c1000000-0000-4000-8000-000000000004', 'Sarah Requester',
     'sarah-requester@test.invalid', 'staff', 'staff', TRUE, TRUE)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.sarah_action_runs
    (id, business_id, requester_id, question, node_id, action_type, risk,
     status, approval_required, expires_at)
  VALUES
    ('c5000000-0000-4000-8000-000000000001',
     'c3000000-0000-4000-8000-000000000001',
     'c4000000-0000-4000-8000-000000000004',
     'High risk test action', 'test-high', 'create_task', 'high',
     'awaiting_approval', TRUE, NOW() + INTERVAL '30 minutes'),
    ('c5000000-0000-4000-8000-000000000002',
     'c3000000-0000-4000-8000-000000000001',
     'c4000000-0000-4000-8000-000000000004',
     'Medium risk test action', 'test-medium', 'create_task', 'medium',
     'awaiting_approval', TRUE, NOW() + INTERVAL '30 minutes')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.sarah_action_approvals
    (run_id, business_id, requester_id, status, expires_at)
  VALUES
    ('c5000000-0000-4000-8000-000000000001',
     'c3000000-0000-4000-8000-000000000001',
     'c4000000-0000-4000-8000-000000000004',
     'pending', NOW() + INTERVAL '30 minutes'),
    ('c5000000-0000-4000-8000-000000000002',
     'c3000000-0000-4000-8000-000000000001',
     'c4000000-0000-4000-8000-000000000004',
     'pending', NOW() + INTERVAL '30 minutes')
  ON CONFLICT (run_id) DO NOTHING;
END;
$fixture$;

SET LOCAL ROLE authenticated;

-- A plain member cannot reject high-risk or medium-risk actions.
SELECT tests.set_sarah_user('c1000000-0000-4000-8000-000000000003');
SELECT tests.assert_sarah_reject_denied(
  'c5000000-0000-4000-8000-000000000001',
  'plain staff cannot reject a high-risk action'
);
SELECT tests.assert_sarah_reject_denied(
  'c5000000-0000-4000-8000-000000000002',
  'plain staff cannot reject a medium-risk action'
);

-- A manager may reject medium-risk but not high-risk actions.
SELECT tests.set_sarah_user('c1000000-0000-4000-8000-000000000002');
SELECT tests.assert_sarah_reject_denied(
  'c5000000-0000-4000-8000-000000000001',
  'manager cannot reject a high-risk action'
);
SELECT * FROM public.reject_sarah_action(
  'c5000000-0000-4000-8000-000000000002',
  'manager-authorized rejection'
);

-- The owner may reject high-risk actions.
SELECT tests.set_sarah_user('c1000000-0000-4000-8000-000000000001');
SELECT * FROM public.reject_sarah_action(
  'c5000000-0000-4000-8000-000000000001',
  'owner-authorized rejection'
);

RESET ROLE;
ROLLBACK;
