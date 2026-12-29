-- AI agent control plane: owner/admin authority, tenant isolation and audit.
-- Run: psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_ai_agent_control_plane.sql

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

CREATE OR REPLACE FUNCTION tests.assert_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_rows integer;
BEGIN
  BEGIN
    EXECUTE p_stmt;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
  EXCEPTION
    WHEN insufficient_privilege OR check_violation OR object_not_in_prerequisite_state THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % -- changed % row(s)', p_description, v_rows;
  END IF;
  RAISE NOTICE 'ok (denied by RLS): %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('a4300000-0000-0000-0000-000000000001', 'ai-owner-a@test.invalid'),
    ('a4300000-0000-0000-0000-000000000002', 'ai-staff-a@test.invalid'),
    ('b4300000-0000-0000-0000-000000000001', 'ai-owner-b@test.invalid')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('a4310000-0000-0000-0000-000000000001', 'AI Control Org A'),
    ('b4310000-0000-0000-0000-000000000001', 'AI Control Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('a4320000-0000-0000-0000-000000000001', 'AI Control Business A', 'a4310000-0000-0000-0000-000000000001'),
    ('b4320000-0000-0000-0000-000000000001', 'AI Control Business B', 'b4310000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('a4330000-0000-0000-0000-000000000001', 'a4320000-0000-0000-0000-000000000001', 'a4300000-0000-0000-0000-000000000001', 'AI Owner A', 'ai-owner-a@test.invalid', 'owner', 'owner', true, true),
    ('a4330000-0000-0000-0000-000000000002', 'a4320000-0000-0000-0000-000000000001', 'a4300000-0000-0000-0000-000000000002', 'AI Staff A', 'ai-staff-a@test.invalid', 'staff', 'staff', true, true),
    ('b4330000-0000-0000-0000-000000000001', 'b4320000-0000-0000-0000-000000000001', 'b4300000-0000-0000-0000-000000000001', 'AI Owner B', 'ai-owner-b@test.invalid', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.ai_agents (id, business_id, role, name, can_execute, requires_human_review, is_active) VALUES
    ('a4340000-0000-0000-0000-000000000001', 'a4320000-0000-0000-0000-000000000001', 'observer', 'AI Control Agent A1', false, true, true),
    ('a4340000-0000-0000-0000-000000000002', 'a4320000-0000-0000-0000-000000000001', 'analyst', 'AI Control Agent A2', false, true, true),
    ('b4340000-0000-0000-0000-000000000001', 'b4320000-0000-0000-0000-000000000001', 'observer', 'AI Control Agent B1', false, true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.sarah_action_runs (
    id, business_id, requester_id, question, node_id, action_type,
    action_payload, risk, status, approval_required
  ) VALUES (
    'a4350000-0000-0000-0000-000000000001',
    'a4320000-0000-0000-0000-000000000001',
    'a4330000-0000-0000-0000-000000000001',
    'AI control pause gate test', 'create_task', 'create_task',
    '{"type":"create_task"}'::jsonb, 'low', 'requested', false
  ), (
    'b4350000-0000-0000-0000-000000000001',
    'b4320000-0000-0000-0000-000000000001',
    'b4330000-0000-0000-0000-000000000001',
    'AI control first-claim initialization',
    'create_task', 'create_task', '{"type":"create_task"}'::jsonb,
    'low', 'requested', false
  ) ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;

-- Group 0: a first-ever action claim creates and locks the default unpaused
-- control row, so a concurrent first pause cannot race past a missing row.
SELECT tests.set_user('b4300000-0000-0000-0000-000000000001');
SELECT tests.assert_true(
  (SELECT status = 'executing' FROM public.claim_sarah_action(
     'b4350000-0000-0000-0000-000000000001', '{"type":"create_task"}'::jsonb)),
  'first Sarah claim succeeds when AI operations have never been paused');
SELECT tests.assert_true(
  (SELECT is_paused = false FROM public.ai_agent_control_state
   WHERE business_id = 'b4320000-0000-0000-0000-000000000001'),
  'first Sarah claim materializes the default unpaused control row');

-- Group 1: owner pauses all agents atomically; every changed agent is audited.
SELECT tests.set_user('a4300000-0000-0000-0000-000000000001');
SELECT tests.assert_true(
  (public.set_ai_agents_active('a4320000-0000-0000-0000-000000000001', false, 'test pause')->>'changed_count')::int = 2,
  'business owner pauses both agents in one call');
SELECT tests.assert_true(
  (SELECT count(*) = 2 AND bool_and(NOT is_active)
   FROM public.ai_agents WHERE business_id = 'a4320000-0000-0000-0000-000000000001'),
  'pause state is persisted for every agent in the owner business');
SELECT tests.assert_true(
  (SELECT count(*) = 2 AND bool_and(previous_is_active AND NOT new_is_active)
   FROM public.ai_agent_control_events WHERE event_scope = 'agent' AND business_id = 'a4320000-0000-0000-0000-000000000001'
     AND previous_is_active AND NOT new_is_active),
  'each pause creates an attributable control audit event');
SELECT tests.assert_true(
  (SELECT is_paused FROM public.ai_agent_control_state
   WHERE business_id = 'a4320000-0000-0000-0000-000000000001'),
  'business-wide pause state is persisted for the runtime gate');
SELECT tests.assert_denied(
  $q$SELECT * FROM public.claim_sarah_action(
     'a4350000-0000-0000-0000-000000000001', '{"type":"create_task"}'::jsonb)$q$,
  'Sarah cannot claim a new action while business AI operations are paused');

-- Group 2: repeated pause is idempotent and does not fabricate audit events.
SELECT tests.assert_true(
  (public.set_ai_agents_active('a4320000-0000-0000-0000-000000000001', false, 'repeat pause')->>'changed_count')::int = 0,
  'repeating pause changes zero rows');
SELECT tests.assert_true(
  (SELECT count(*) = 3 FROM public.ai_agent_control_events
   WHERE business_id = 'a4320000-0000-0000-0000-000000000001'),
  'no duplicate audit event is written for a no-op');

-- Group 3: ordinary member cannot pause/resume or directly mutate the registry.
SELECT tests.set_user('a4300000-0000-0000-0000-000000000002');
SELECT tests.assert_denied(
  $q$SELECT public.set_ai_agents_active('a4320000-0000-0000-0000-000000000001', true, 'unauthorized resume')$q$,
  'ordinary staff cannot invoke the owner/admin pause RPC');
SELECT tests.assert_denied(
  $q$UPDATE public.ai_agents SET is_active = true
     WHERE id = 'a4340000-0000-0000-0000-000000000001'$q$,
  'ordinary staff cannot directly change agent active state');
SELECT tests.assert_true(
  (SELECT count(*) = 2 AND bool_and(NOT is_active)
   FROM public.ai_agents WHERE business_id = 'a4320000-0000-0000-0000-000000000001'),
  'unauthorized attempts leave agents paused');
SELECT tests.assert_denied(
  $q$INSERT INTO public.ai_agent_control_events
     (business_id, agent_id, actor_staff_id, actor_user_id, previous_is_active, new_is_active)
     VALUES ('a4320000-0000-0000-0000-000000000001',
             'a4340000-0000-0000-0000-000000000001',
             'a4330000-0000-0000-0000-000000000002',
             'a4300000-0000-0000-0000-000000000002', false, true)$q$,
  'ordinary staff cannot forge control audit events');

-- Group 4: a different business owner cannot control or read Business A.
SELECT tests.set_user('b4300000-0000-0000-0000-000000000001');
SELECT tests.assert_denied(
  $q$SELECT public.set_ai_agents_active('a4320000-0000-0000-0000-000000000001', true, 'cross-tenant')$q$,
  'Business B owner cannot resume Business A agents');
SELECT tests.assert_true(
  (SELECT count(*) = 0 FROM public.ai_agent_control_events
   WHERE business_id = 'a4320000-0000-0000-0000-000000000001'),
  'Business B owner cannot read Business A control audit events');
SELECT tests.assert_true(
  (SELECT count(*) = 0 FROM public.ai_agents
   WHERE business_id = 'a4320000-0000-0000-0000-000000000001'),
  'Business B owner cannot read Business A agent registry');

-- Group 5: owner can resume; the audit chain records the inverse transition.
SELECT tests.set_user('a4300000-0000-0000-0000-000000000001');
SELECT tests.assert_true(
  (public.set_ai_agents_active('a4320000-0000-0000-0000-000000000001', true, 'test resume')->>'changed_count')::int = 2,
  'business owner resumes both agents');
SELECT tests.assert_true(
  (SELECT count(*) = 6
     AND count(*) FILTER (WHERE event_scope = 'agent' AND NOT previous_is_active AND new_is_active) = 2
     AND count(*) FILTER (WHERE event_scope = 'business' AND NOT previous_is_active AND new_is_active) = 1
   FROM public.ai_agent_control_events
   WHERE business_id = 'a4320000-0000-0000-0000-000000000001'),
  'resume events record the prior and resulting states');
SELECT tests.assert_true(
  (SELECT NOT is_paused FROM public.ai_agent_control_state
   WHERE business_id = 'a4320000-0000-0000-0000-000000000001'),
  'business-wide pause state clears on resume');
SELECT tests.assert_true(
  (SELECT status = 'executing' FROM public.claim_sarah_action(
     'a4350000-0000-0000-0000-000000000001', '{"type":"create_task"}'::jsonb)),
  'Sarah can claim a new action again after owner/admin resumes agents');

ROLLBACK;
