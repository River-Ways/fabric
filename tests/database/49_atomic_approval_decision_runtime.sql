-- Runtime journey tests for the atomic approval decision RPC.
-- Uses isolated fixtures and rolls the entire test back.
\set ON_ERROR_STOP on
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
  IF p_cond IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: % (got %)', p_description, p_cond;
  END IF;
  RAISE NOTICE 'PASS: %', p_description;
END $$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- Two isolated businesses and one active staff identity in each.
INSERT INTO auth.users (id, email) VALUES
  ('a1000000-0000-0000-0000-000000000001', 'approval-a@runtime.test'),
  ('a1000000-0000-0000-0000-000000000002', 'approval-requester@runtime.test'),
  ('b1000000-0000-0000-0000-000000000001', 'approval-b@runtime.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('a2000000-0000-0000-0000-000000000001', 'Approval Runtime Org A'),
  ('b2000000-0000-0000-0000-000000000001', 'Approval Runtime Org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('a3000000-0000-0000-0000-000000000001', 'Approval Runtime Business A', 'a2000000-0000-0000-0000-000000000001'),
  ('b3000000-0000-0000-0000-000000000001', 'Approval Runtime Business B', 'b2000000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff
  (id, business_id, user_id, name, email, role, member_kind, is_active, active)
VALUES
  ('a1000000-0000-0000-0000-000000000001', 'a3000000-0000-0000-0000-000000000001',
   'a1000000-0000-0000-0000-000000000001', 'Approval Actor A', 'approval-a@runtime.test', 'staff', 'staff', TRUE, TRUE),
  ('a1000000-0000-0000-0000-000000000002', 'a3000000-0000-0000-0000-000000000001',
   'a1000000-0000-0000-0000-000000000002', 'Approval Requester A', 'approval-requester@runtime.test', 'staff', 'staff', TRUE, TRUE),
  ('b1000000-0000-0000-0000-000000000001', 'b3000000-0000-0000-0000-000000000001',
   'b1000000-0000-0000-0000-000000000001', 'Approval Actor B', 'approval-b@runtime.test', 'staff', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

-- Direct approval authority for the positive approve/reject paths only.
INSERT INTO public.authority_graph
  (business_id, staff_id, entity_type, authority_type, approval_limit, is_active)
VALUES
  ('a3000000-0000-0000-0000-000000000001',
   'a1000000-0000-0000-0000-000000000001', 'expense', 'approve', 10000, TRUE)
ON CONFLICT DO NOTHING;

INSERT INTO public.approvals
  (id, business_id, entity_type, entity_id, requester_id, current_step, total_steps, status, amount, description)
VALUES
  ('a4000000-0000-0000-0000-000000000001', 'a3000000-0000-0000-0000-000000000001',
   'expense', 'a5000000-0000-0000-0000-000000000001',
   'a1000000-0000-0000-0000-000000000002', 1, 1, 'pending', 125, 'Runtime approve'),
  ('a4000000-0000-0000-0000-000000000002', 'a3000000-0000-0000-0000-000000000001',
   'expense', 'a5000000-0000-0000-0000-000000000002',
   'a1000000-0000-0000-0000-000000000002', 1, 1, 'pending', 125, 'Runtime reject'),
  ('a4000000-0000-0000-0000-000000000003', 'b3000000-0000-0000-0000-000000000001',
   'expense', 'b5000000-0000-0000-0000-000000000001',
   'b1000000-0000-0000-0000-000000000001', 1, 1, 'pending', 125, 'Cross-tenant'),
  ('a4000000-0000-0000-0000-000000000004', 'a3000000-0000-0000-0000-000000000001',
   'payroll', 'a5000000-0000-0000-0000-000000000004',
   'a1000000-0000-0000-0000-000000000002', 1, 1, 'pending', 125, 'No authority rollback'),
  ('a4000000-0000-0000-0000-000000000005', 'a3000000-0000-0000-0000-000000000001',
   'expense', 'a5000000-0000-0000-0000-000000000005',
   'a1000000-0000-0000-0000-000000000002', 1, 2, 'pending', 125, 'Multi-step approval');

SET LOCAL ROLE authenticated;
SELECT tests.set_user('a1000000-0000-0000-0000-000000000001');

-- Positive final approval: action row and canonical status both persist.
SELECT public.decide_approval(
  'a4000000-0000-0000-0000-000000000001', 'approve', 'runtime approval'
);
SELECT tests.assert_true(
  (SELECT status = 'approved' FROM public.approvals WHERE id = 'a4000000-0000-0000-0000-000000000001'),
  'approve transitions the canonical approval to approved'
);
SELECT tests.assert_true(
  (SELECT count(*) = 1 FROM public.approval_actions
   WHERE approval_id = 'a4000000-0000-0000-0000-000000000001'
     AND action = 'approve' AND approver_id = 'a1000000-0000-0000-0000-000000000001'),
  'approve appends exactly one actor-bound audit action'
);
SELECT tests.assert_true(
  (SELECT count(*) = 1 FROM public.business_events
   WHERE business_id = 'a3000000-0000-0000-0000-000000000001'
     AND event_type = 'approval_approved'
     AND entity_type = 'approval'
     AND entity_id = 'a4000000-0000-0000-0000-000000000001'
     AND actor_id = 'a1000000-0000-0000-0000-000000000001'
     AND processed IS TRUE
     AND processing_error IS NULL),
  'final approval publishes one processed actor-attributed business event'
);
SELECT tests.assert_true(
  EXISTS (SELECT 1 FROM public.entity_freshness
   WHERE business_id = 'a3000000-0000-0000-0000-000000000001'
     AND entity_type = 'approval'
     AND entity_id = 'a4000000-0000-0000-0000-000000000001'
     AND last_event_type = 'approval_approved'),
  'approval event runs the registered freshness handler'
);
SELECT tests.assert_true(
  EXISTS (SELECT 1 FROM public.action_protocol_runs
   WHERE business_id = 'a3000000-0000-0000-0000-000000000001'
     AND context->>'approval_id' = 'a4000000-0000-0000-0000-000000000001'),
  'final approval event automatically starts its action protocol'
);

-- Protocol starts only after final approval and is idempotent for the same
-- approval. The run captures the exact action and event evidence.
DO $$
DECLARE
  v_protocol_id UUID;
  v_protocol_repeat_id UUID;
  v_protocol_count INTEGER;
  v_protocol_context JSONB;
  v_protocol_steps JSONB;
  v_protocol_current_step TEXT;
  v_event_id UUID;
  v_action_id UUID;
  v_protocol_initiator UUID;
BEGIN
  SELECT id INTO v_event_id
  FROM public.business_events
  WHERE business_id = 'a3000000-0000-0000-0000-000000000001'
    AND event_type = 'approval_approved'
    AND entity_type = 'approval'
    AND entity_id = 'a4000000-0000-0000-0000-000000000001'
    AND actor_id = 'a1000000-0000-0000-0000-000000000001'
  LIMIT 1;

  SELECT id INTO v_action_id
  FROM public.approval_actions
  WHERE approval_id = 'a4000000-0000-0000-0000-000000000001'
    AND approver_id = 'a1000000-0000-0000-0000-000000000001'
    AND action = 'approve'
  ORDER BY created_at DESC
  LIMIT 1;

  v_protocol_id := public.start_approval_protocol(
    'a3000000-0000-0000-0000-000000000001',
    'a4000000-0000-0000-0000-000000000001',
    'a1000000-0000-0000-0000-000000000001'
  );
  v_protocol_repeat_id := public.start_approval_protocol(
    'a3000000-0000-0000-0000-000000000001',
    'a4000000-0000-0000-0000-000000000001',
    'a1000000-0000-0000-0000-000000000001'
  );

  SELECT count(*) INTO v_protocol_count
  FROM public.action_protocol_runs
  WHERE business_id = 'a3000000-0000-0000-0000-000000000001'
    AND context->>'approval_id' = 'a4000000-0000-0000-0000-000000000001';

  SELECT context, steps, current_step, initiator_id
  INTO v_protocol_context, v_protocol_steps,
       v_protocol_current_step, v_protocol_initiator
  FROM public.action_protocol_runs
  WHERE business_id = 'a3000000-0000-0000-0000-000000000001'
    AND context->>'approval_id' = 'a4000000-0000-0000-0000-000000000001'
  LIMIT 1;

  IF v_protocol_id IS DISTINCT FROM v_protocol_repeat_id
     OR v_protocol_count <> 1
     OR v_protocol_initiator IS DISTINCT FROM 'a1000000-0000-0000-0000-000000000001'::uuid
     OR v_protocol_current_step IS DISTINCT FROM 'AUTHORIZE'
     OR jsonb_array_length(v_protocol_steps) <> 4
     OR v_protocol_context->>'approval_event_id' IS DISTINCT FROM v_event_id::text
     OR v_protocol_context->>'approval_action_id' IS DISTINCT FROM v_action_id::text
     OR v_protocol_steps->2->>'note' IS NULL
     OR v_protocol_steps->2->>'note' LIKE '%template%' THEN
    RAISE EXCEPTION 'TEST FAIL: protocol run is not idempotent or evidence-backed';
  END IF;
  RAISE NOTICE 'PASS: final approval starts one evidence-backed, idempotent protocol run';
END $$;

-- A multi-step approval remains pending after the first step and only reaches
-- approved after its configured final step.
SELECT public.decide_approval(
  'a4000000-0000-0000-0000-000000000005', 'approve', 'step one'
);
SELECT tests.assert_true(
  (SELECT status = 'pending' AND current_step = 2
   FROM public.approvals WHERE id = 'a4000000-0000-0000-0000-000000000005'),
  'intermediate approval advances the step without finalizing the request'
);
SELECT tests.assert_true(
  (SELECT count(*) = 1 FROM public.business_events
   WHERE event_type = 'approval_step_approved'
     AND entity_type = 'approval'
     AND entity_id = 'a4000000-0000-0000-0000-000000000005'
     AND processed IS TRUE),
  'intermediate approval publishes a step event without final approval'
);
DO $$
BEGIN
  BEGIN
    PERFORM public.start_approval_protocol(
      'a3000000-0000-0000-0000-000000000001',
      'a4000000-0000-0000-0000-000000000005',
      'a1000000-0000-0000-0000-000000000001'
    );
    RAISE EXCEPTION 'TEST FAIL: protocol started before final approval';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: protocol requires final approval';
  END;
END $$;
SELECT tests.assert_true(
  NOT EXISTS (SELECT 1 FROM public.action_protocol_runs
   WHERE business_id = 'a3000000-0000-0000-0000-000000000001'
     AND context->>'approval_id' = 'a4000000-0000-0000-0000-000000000005'),
  'intermediate approval creates no protocol run'
);
SELECT public.decide_approval(
  'a4000000-0000-0000-0000-000000000005', 'approve', 'step two'
);
SELECT tests.assert_true(
  (SELECT status = 'approved' AND current_step = 3
   FROM public.approvals WHERE id = 'a4000000-0000-0000-0000-000000000005'),
  'final approval completes the configured multi-step chain'
);
SELECT tests.assert_true(
  (SELECT count(*) = 2 FROM public.approval_actions
   WHERE approval_id = 'a4000000-0000-0000-0000-000000000005'),
  'each multi-step decision has its own audit action'
);

-- The protocol entry point rejects a browser-supplied different initiator.
DO $$
BEGIN
  BEGIN
    PERFORM public.start_approval_protocol(
      'a3000000-0000-0000-0000-000000000001',
      'a4000000-0000-0000-0000-000000000001',
      'b1000000-0000-0000-0000-000000000001'
    );
    RAISE EXCEPTION 'TEST FAIL: protocol accepted a forged initiator';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: protocol rejects a forged initiator';
  END;
END $$;

-- Positive reject: status and reject action are committed together.
SELECT public.decide_approval(
  'a4000000-0000-0000-0000-000000000002', 'reject', 'runtime rejection'
);
SELECT tests.assert_true(
  (SELECT status = 'rejected' FROM public.approvals WHERE id = 'a4000000-0000-0000-0000-000000000002'),
  'reject transitions the canonical approval to rejected'
);
SELECT tests.assert_true(
  (SELECT count(*) = 1 FROM public.approval_actions
   WHERE approval_id = 'a4000000-0000-0000-0000-000000000002'
     AND action = 'reject' AND approver_id = 'a1000000-0000-0000-0000-000000000001'),
  'reject appends exactly one actor-bound audit action'
);
SELECT tests.assert_true(
  (SELECT count(*) = 1 FROM public.business_events
   WHERE event_type = 'approval_rejected'
     AND entity_type = 'approval'
     AND entity_id = 'a4000000-0000-0000-0000-000000000002'
     AND actor_id = 'a1000000-0000-0000-0000-000000000001'
     AND processed IS TRUE
     AND processing_error IS NULL),
  'rejection publishes one processed actor-attributed business event'
);

-- Cross-tenant attempt must fail and leave the foreign approval untouched.
DO $$
BEGIN
  BEGIN
    PERFORM public.decide_approval(
      'a4000000-0000-0000-0000-000000000003', 'approve', 'cross-tenant attempt'
    );
    RAISE EXCEPTION 'TEST FAIL: cross-tenant decision was accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-tenant decision is denied';
  END;
END $$;
SELECT tests.assert_true(
  NOT EXISTS (SELECT 1 FROM public.business_events
   WHERE entity_type = 'approval'
     AND entity_id = 'a4000000-0000-0000-0000-000000000003'),
  'cross-tenant denial emits no business event'
);
SELECT tests.assert_true(
  (SELECT status = 'pending' FROM public.approvals WHERE id = 'a4000000-0000-0000-0000-000000000003')
  AND (SELECT count(*) = 0 FROM public.approval_actions
       WHERE approval_id = 'a4000000-0000-0000-0000-000000000003'),
  'cross-tenant denial creates no status or audit side effect'
);

-- No authority: the final-status trigger rejects after the RPC has inserted
-- its action row. The surrounding transaction/subtransaction must roll back
-- both writes, proving there is no orphan audit action.
DO $$
BEGIN
  BEGIN
    PERFORM public.decide_approval(
      'a4000000-0000-0000-0000-000000000004', 'approve', 'must roll back'
    );
    RAISE EXCEPTION 'TEST FAIL: approval without authority was accepted';
  EXCEPTION WHEN insufficient_privilege OR raise_exception THEN
    IF SQLERRM LIKE 'TEST FAIL:%' THEN RAISE; END IF;
    RAISE NOTICE 'PASS: approval without authority is rejected';
  END;
END $$;
SELECT tests.assert_true(
  (SELECT status = 'pending' FROM public.approvals WHERE id = 'a4000000-0000-0000-0000-000000000004')
  AND (SELECT count(*) = 0 FROM public.approval_actions
       WHERE approval_id = 'a4000000-0000-0000-0000-000000000004'),
  'failed approval rolls back both status and audit action'
);

RESET ROLE;
ROLLBACK;
