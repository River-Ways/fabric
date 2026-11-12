-- Regression coverage for atomic approval decisions.
-- Run after the complete migration chain in the disposable verification DB.

BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('e4600000-0000-0000-0000-000000000001', 'approval-owner@integrity.test'),
  ('e4600000-0000-0000-0000-000000000002', 'approval-requester@integrity.test'),
  ('e4600000-0000-0000-0000-000000000003', 'approval-authorized@integrity.test'),
  ('e4600000-0000-0000-0000-000000000004', 'approval-unrelated@integrity.test'),
  ('e4600000-0000-0000-0000-000000000005', 'approval-delegate@integrity.test'),
  ('e4600000-0000-0000-0000-000000000006', 'approval-future@integrity.test'),
  ('e4600000-0000-0000-0000-000000000007', 'approval-scoped@integrity.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name)
VALUES
  ('e4601000-0000-0000-0000-000000000001', 'Approval Integrity Org'),
  ('e4601000-0000-0000-0000-000000000002', 'Foreign Approval Org')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id)
VALUES
  ('e4602000-0000-0000-0000-000000000001', 'Approval Integrity Business', 'e4601000-0000-0000-0000-000000000001'),
  ('e4602000-0000-0000-0000-000000000002', 'Foreign Approval Business', 'e4601000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
VALUES
  ('e4600000-0000-0000-0000-000000000001', 'e4602000-0000-0000-0000-000000000001', 'e4600000-0000-0000-0000-000000000001', 'Approval Owner', 'Approval Owner', 'approval-owner@integrity.test', 'owner', 'owner', TRUE, TRUE),
  ('e4600000-0000-0000-0000-000000000002', 'e4602000-0000-0000-0000-000000000001', 'e4600000-0000-0000-0000-000000000002', 'Approval Requester', 'Approval Requester', 'approval-requester@integrity.test', 'staff', 'staff', TRUE, TRUE),
  ('e4600000-0000-0000-0000-000000000003', 'e4602000-0000-0000-0000-000000000001', 'e4600000-0000-0000-0000-000000000003', 'Approval Authority', 'Approval Authority', 'approval-authorized@integrity.test', 'manager', 'staff', TRUE, TRUE),
  ('e4600000-0000-0000-0000-000000000004', 'e4602000-0000-0000-0000-000000000001', 'e4600000-0000-0000-0000-000000000004', 'Unrelated Staff', 'Unrelated Staff', 'approval-unrelated@integrity.test', 'staff', 'staff', TRUE, TRUE),
  ('e4600000-0000-0000-0000-000000000005', 'e4602000-0000-0000-0000-000000000001', 'e4600000-0000-0000-0000-000000000005', 'Approval Delegate', 'Approval Delegate', 'approval-delegate@integrity.test', 'staff', 'staff', TRUE, TRUE),
  ('e4600000-0000-0000-0000-000000000006', 'e4602000-0000-0000-0000-000000000001', 'e4600000-0000-0000-0000-000000000006', 'Future Approver', 'Future Approver', 'approval-future@integrity.test', 'staff', 'staff', TRUE, TRUE),
  ('e4600000-0000-0000-0000-000000000007', 'e4602000-0000-0000-0000-000000000001', 'e4600000-0000-0000-0000-000000000007', 'Scoped Approver', 'Scoped Approver', 'approval-scoped@integrity.test', 'staff', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.authority_graph (
  business_id, staff_id, entity_type, authority_type, approval_limit, is_active
) VALUES (
  'e4602000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000001',
  'expense',
  'approve',
  NULL,
  TRUE
), (
  'e4602000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000003',
  'expense',
  'approve',
  500,
  TRUE
), (
  'e4602000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000002',
  'expense',
  'approve',
  500,
  TRUE
);
INSERT INTO public.authority_graph (
  business_id, staff_id, delegate_to, entity_type, authority_type,
  approval_limit, delegation_active, is_active
) VALUES (
  'e4602000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000005',
  'expense',
  'approve',
  500,
  TRUE,
  TRUE
);

INSERT INTO public.authority_graph (
  business_id, staff_id, entity_type, authority_type, approval_limit, valid_from, is_active
) VALUES (
  'e4602000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000006',
  'expense',
  'approve',
  500,
  NOW() + INTERVAL '1 day',
  TRUE
);
INSERT INTO public.authority_graph (
  business_id, staff_id, entity_type, authority_type, scope_type, scope_id, approval_limit, is_active
) VALUES (
  'e4602000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000007',
  'expense',
  'approve',
  'branch',
  'e4605000-0000-0000-0000-000000000001',
  500,
  TRUE
);

INSERT INTO public.approvals (
  id, business_id, entity_type, entity_id, requester_id,
  current_step, total_steps, status, amount, description
) VALUES (
  'e4603000-0000-0000-0000-000000000001',
  'e4602000-0000-0000-0000-000000000001',
  'expense',
  'e4604000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000002',
  1, 3, 'pending', 125, 'Atomic approval rejection probe'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.approvals (
  id, business_id, entity_type, entity_id, requester_id,
  current_step, total_steps, status, amount, description
) VALUES (
  'e4603000-0000-0000-0000-000000000003',
  'e4602000-0000-0000-0000-000000000001',
  'expense',
  'e4604000-0000-0000-0000-000000000003',
  'e4600000-0000-0000-0000-000000000002',
  1, 2, 'pending', 125, 'Multi-step approval repeat actor probe'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.approvals (
  id, business_id, entity_type, entity_id, requester_id,
  current_step, total_steps, status, amount, description
) VALUES (
  'e4603000-0000-0000-0000-000000000004',
  'e4602000-0000-0000-0000-000000000001',
  'expense',
  'e4604000-0000-0000-0000-000000000004',
  'e4600000-0000-0000-0000-000000000002',
  1, 2, 'pending', 125, 'Delegated approval visibility probe'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.approvals (
  id, business_id, entity_type, entity_id, requester_id,
  current_step, total_steps, status, amount, description
) VALUES
 ('e4603000-0000-0000-0000-000000000005',
  'e4602000-0000-0000-0000-000000000001', 'expense',
  'e4604000-0000-0000-0000-000000000005',
  'e4600000-0000-0000-0000-000000000002', 1, 1, 'pending', 125, 'Future authority probe'),
 ('e4603000-0000-0000-0000-000000000006',
  'e4602000-0000-0000-0000-000000000001', 'expense',
  'e4604000-0000-0000-0000-000000000006',
  'e4600000-0000-0000-0000-000000000002', 1, 1, 'pending', 125, 'Scoped authority probe')
ON CONFLICT (id) DO NOTHING;

-- Linked expense claims let the generic approval RPC commit entity state
-- and approval history together; intermediate steps remain pending.
INSERT INTO public.expense_claims (
  id, business_id, staff_id, amount, description, status, expense_date, approval_id
) VALUES
 (
  'e4604000-0000-0000-0000-000000000001',
  'e4602000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000002',
  125, 'Atomic approval claim fixture', 'pending', CURRENT_DATE,
  'e4603000-0000-0000-0000-000000000001'
 ),
 (
  'e4604000-0000-0000-0000-000000000003',
  'e4602000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000002',
  125, 'Multi-step approval claim fixture', 'pending', CURRENT_DATE,
  'e4603000-0000-0000-0000-000000000003'
)
ON CONFLICT (id) DO NOTHING;

-- A dedicated rule exercises role-specific sequencing. The owner is broadly
-- authorized but must not be able to skip the configured manager first step.
INSERT INTO public.approval_rules (
  business_id, name, type, min_amount, max_amount, required_approvers, active
) VALUES (
  'e4602000-0000-0000-0000-000000000001',
  'Step authority regression',
  'expense',
  300,
  500,
  '[{"level":1,"role":"manager"},{"level":2,"role":"owner"}]'::jsonb,
  TRUE
);

-- A lower-precedence overlapping rule must not hide the manager selected by
-- the higher-minimum rule above. Queue visibility and decision RPCs use the
-- same precedence (minimum amount, then newest creation time).
INSERT INTO public.approval_rules (
  business_id, name, type, min_amount, max_amount, required_approvers, active
) VALUES (
  'e4602000-0000-0000-0000-000000000001',
  'Lower precedence overlap regression',
  'expense',
  0,
  500,
  '[{"level":1,"role":"director"}]'::jsonb,
  TRUE
);

INSERT INTO public.approvals (
  id, business_id, entity_type, entity_id, requester_id,
  current_step, total_steps, status, amount, description
) VALUES (
  'e4603000-0000-0000-0000-000000000007',
  'e4602000-0000-0000-0000-000000000001',
  'expense',
  'e4604000-0000-0000-0000-000000000007',
  'e4600000-0000-0000-0000-000000000002',
  1, 2, 'pending', 400, 'Configured manager then owner approval'
);

INSERT INTO public.expense_claims (
  id, business_id, staff_id, amount, description, status, expense_date, approval_id
) VALUES (
  'e4604000-0000-0000-0000-000000000007',
  'e4602000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000002',
  400, 'Configured two-step approval fixture', 'pending', CURRENT_DATE,
  'e4603000-0000-0000-0000-000000000007'
);

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000003', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $authorized_queue_visibility$
DECLARE v_approvals INTEGER; v_actions INTEGER; v_view INTEGER; v_actionable INTEGER;
BEGIN
  SELECT count(*) INTO v_approvals FROM public.approvals
  WHERE id = 'e4603000-0000-0000-0000-000000000001';
  SELECT count(*) INTO v_actions FROM public.approval_actions
  WHERE approval_id = 'e4603000-0000-0000-0000-000000000001';
  SELECT count(*) INTO v_actionable FROM public.current_actionable_approval_ids() AS actionable(id)
  WHERE id IN ('e4603000-0000-0000-0000-000000000001', 'e4603000-0000-0000-0000-000000000003');
  SELECT count(*) INTO v_view FROM public.approval_requests
  WHERE id = 'e4603000-0000-0000-0000-000000000001';
  IF v_approvals <> 1 OR v_actions <> 0 OR v_view <> 1 OR v_actionable <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: configured approver cannot see pending approval before acting (approvals %, actions %, view %)', v_approvals, v_actions, v_view;
  END IF;
  RAISE NOTICE 'PASS: configured approver can see pending approval before first action';
END
$authorized_queue_visibility$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000004', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $unrelated_queue_visibility$
DECLARE v_approvals INTEGER; v_actions INTEGER; v_view INTEGER; v_actionable INTEGER;
BEGIN
  SELECT count(*) INTO v_approvals FROM public.approvals
  WHERE id IN ('e4603000-0000-0000-0000-000000000001','e4603000-0000-0000-0000-000000000004');
  SELECT count(*) INTO v_actions FROM public.approval_actions
  WHERE approval_id IN ('e4603000-0000-0000-0000-000000000001','e4603000-0000-0000-0000-000000000004');
  SELECT count(*) INTO v_actionable FROM public.current_actionable_approval_ids() AS actionable(id)
  WHERE id IN ('e4603000-0000-0000-0000-000000000001','e4603000-0000-0000-0000-000000000004');
  SELECT count(*) INTO v_view FROM public.approval_requests
  WHERE id IN ('e4603000-0000-0000-0000-000000000001','e4603000-0000-0000-0000-000000000004');
  IF v_approvals <> 0 OR v_actions <> 0 OR v_view <> 0 OR v_actionable <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: unrelated staff can see approval queue data (base %, audit %, view %, actionable %)', v_approvals, v_actions, v_view;
  END IF;
  RAISE NOTICE 'PASS: unrelated staff cannot see approval queue, view or audit';
END
$unrelated_queue_visibility$;

-- Delegated approvers must also see a pending request before they have an
-- approval_actions row; delegation is business-, entity- and amount-scoped.
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000005', 'role', 'authenticated')::TEXT,
  FALSE
);
DO $delegated_queue_visibility$
DECLARE v_approval INTEGER; v_view INTEGER; v_actionable INTEGER;
BEGIN
  SELECT count(*) INTO v_approval FROM public.approvals
  WHERE id = 'e4603000-0000-0000-0000-000000000004';
  SELECT count(*) INTO v_view FROM public.approval_requests
  WHERE id = 'e4603000-0000-0000-0000-000000000004';
  SELECT count(*) INTO v_actionable FROM public.current_actionable_approval_ids() AS actionable(id)
  WHERE id = 'e4603000-0000-0000-0000-000000000004';
  IF v_approval <> 1 OR v_view <> 1 OR v_actionable <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: delegated approver cannot see an eligible pending request (base %, view %, actionable %)', v_approval, v_view, v_actionable;
  END IF;
  RAISE NOTICE 'PASS: delegated approver can see eligible pending approval before acting';
END
$delegated_queue_visibility$;

-- Future-dated and non-business-scoped authority must not leak into the queue
-- or pass the server-side decision gate.
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000006', 'role', 'authenticated')::TEXT,
  FALSE
);
DO $future_authority_denied$
DECLARE v_visible INTEGER; v_actionable INTEGER;
BEGIN
  SELECT count(*) INTO v_visible FROM public.approvals WHERE id = 'e4603000-0000-0000-0000-000000000005';
  SELECT count(*) INTO v_actionable FROM public.current_actionable_approval_ids() AS actionable(id)
  WHERE id = 'e4603000-0000-0000-0000-000000000005';
  IF v_visible <> 0 OR v_actionable <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: future-dated authority appeared in approval queue';
  END IF;
  BEGIN
    PERFORM public.decide_approval_request('e4603000-0000-0000-0000-000000000005', 'approve', 'Future grant must not work');
    RAISE EXCEPTION 'TEST FAIL: future-dated authority approved a request';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%Approval blocked:%' THEN RAISE; END IF;
  END;
  RAISE NOTICE 'PASS: future-dated authority cannot see or approve requests';
END
$future_authority_denied$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000007', 'role', 'authenticated')::TEXT,
  FALSE
);
DO $scoped_authority_denied$
DECLARE v_visible INTEGER; v_actionable INTEGER;
BEGIN
  SELECT count(*) INTO v_visible FROM public.approvals WHERE id = 'e4603000-0000-0000-0000-000000000006';
  SELECT count(*) INTO v_actionable FROM public.current_actionable_approval_ids() AS actionable(id)
  WHERE id = 'e4603000-0000-0000-0000-000000000006';
  IF v_visible <> 0 OR v_actionable <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: branch-scoped authority appeared as business-wide approval';
  END IF;
  BEGIN
    PERFORM public.decide_approval_request('e4603000-0000-0000-0000-000000000006', 'approve', 'Scoped grant must not work');
    RAISE EXCEPTION 'TEST FAIL: branch-scoped authority approved a business-wide request';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%Approval blocked:%' THEN RAISE; END IF;
  END;
  RAISE NOTICE 'PASS: non-business-scoped authority cannot see or approve business-wide requests';
END
$scoped_authority_denied$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000002', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $cross_business_insert$
BEGIN
  INSERT INTO public.approvals (
    id, business_id, entity_type, entity_id, requester_id, status, amount, description
  ) VALUES (
    'e4603000-0000-0000-0000-000000000002',
    'e4602000-0000-0000-0000-000000000002',
    'expense',
    'e4604000-0000-0000-0000-000000000002',
    'e4600000-0000-0000-0000-000000000002',
    'pending',
    50,
    'Cross-business requester attack'
  );
  RAISE EXCEPTION 'TEST FAIL: requester created an approval in another business';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: approval request creation is bound to requester business';
END
$cross_business_insert$;

DO $self_approval$
BEGIN
  PERFORM public.decide_approval_request(
    'e4603000-0000-0000-0000-000000000001',
    'approve',
    'Requester has approval authority'
  );
  RAISE EXCEPTION 'TEST FAIL: requester approved their own approval request';
EXCEPTION WHEN insufficient_privilege THEN
  IF SQLERRM NOT LIKE '%cannot approve or reject your own request%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: requester cannot self-approve even with matching authority';
END
$self_approval$;
DO $self_actionable$
DECLARE v_actionable INTEGER;
BEGIN
  SELECT count(*) INTO v_actionable FROM public.current_actionable_approval_ids() AS actionable(id)
  WHERE id = 'e4603000-0000-0000-0000-000000000001';
  IF v_actionable <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: requester sees their own request as actionable';
  END IF;
  RAISE NOTICE 'PASS: requester does not receive actionable approval IDs';
END
$self_actionable$;


SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000003', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $repeat_approver$
DECLARE v_result RECORD; v_actions INTEGER;
BEGIN
  SELECT * INTO v_result FROM public.decide_approval_request(
    'e4603000-0000-0000-0000-000000000003',
    'approve',
    'First approval level'
  );
  IF v_result.decision_status <> 'pending' OR v_result.current_level <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: first approval did not advance to the next level';
  END IF;

  BEGIN
    PERFORM public.decide_approval_request(
      'e4603000-0000-0000-0000-000000000003',
      'approve',
      'Same approver attempted another level'
    );
    RAISE EXCEPTION 'TEST FAIL: same approver completed multiple approval levels';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM NOT LIKE '%already acted on this approval request%' THEN RAISE; END IF;
  END;

  SELECT count(*) INTO v_actions FROM public.approval_actions
  WHERE approval_id = 'e4603000-0000-0000-0000-000000000003';
  IF v_actions <> 1 THEN RAISE EXCEPTION 'TEST FAIL: repeated approver wrote a second decision'; END IF;

  SELECT count(*) INTO v_actions FROM public.current_actionable_approval_ids() AS actionable(id)
  WHERE id = 'e4603000-0000-0000-0000-000000000003';
  IF v_actions <> 0 THEN RAISE EXCEPTION 'TEST FAIL: prior approver still appears actionable at the next level'; END IF;
  RAISE NOTICE 'PASS: one approver cannot act on multiple levels of the same request';
END
$repeat_approver$;

-- Enforce the configured role at each step, not merely general authority.
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000001', 'role', 'authenticated')::TEXT,
  FALSE
);
DO $configured_step_owner_cannot_skip$
DECLARE v_actionable INTEGER;
BEGIN
  SELECT count(*) INTO v_actionable
  FROM public.current_actionable_approval_ids() AS actionable(id)
  WHERE id = 'e4603000-0000-0000-0000-000000000007';
  IF v_actionable <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: owner appears actionable before the configured manager step';
  END IF;
  BEGIN
    PERFORM public.decide_approval_request(
      'e4603000-0000-0000-0000-000000000007',
      'approve',
      'Owner attempted to skip manager'
    );
    RAISE EXCEPTION 'TEST FAIL: owner skipped the configured manager step';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM NOT LIKE '%requires the manager role%' THEN RAISE; END IF;
  END;
  IF (SELECT current_step FROM public.approvals
      WHERE id = 'e4603000-0000-0000-0000-000000000007') <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: rejected out-of-order actor changed approval state';
  END IF;
  RAISE NOTICE 'PASS: generally authorized owner cannot skip configured manager step';
END
$configured_step_owner_cannot_skip$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000003', 'role', 'authenticated')::TEXT,
  FALSE
);
DO $configured_manager_then_owner$
DECLARE v_result RECORD; v_actionable INTEGER;
BEGIN
  SELECT count(*) INTO v_actionable
  FROM public.current_actionable_approval_ids() AS actionable(id)
  WHERE id = 'e4603000-0000-0000-0000-000000000007';
  IF v_actionable <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: configured manager is not actionable at step 1';
  END IF;
  SELECT * INTO v_result FROM public.decide_approval_request(
    'e4603000-0000-0000-0000-000000000007',
    'approve',
    'Configured manager approval'
  );
  IF v_result.decision_status <> 'pending' OR v_result.current_level <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: configured manager did not advance the approval to level 2';
  END IF;
END
$configured_manager_then_owner$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000001', 'role', 'authenticated')::TEXT,
  FALSE
);
DO $configured_owner_finishes$
DECLARE v_result RECORD; v_status TEXT; v_actionable INTEGER;
BEGIN
  SELECT count(*) INTO v_actionable
  FROM public.current_actionable_approval_ids() AS actionable(id)
  WHERE id = 'e4603000-0000-0000-0000-000000000007';
  IF v_actionable <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: configured owner is not actionable at step 2';
  END IF;
  SELECT * INTO v_result FROM public.decide_approval_request(
    'e4603000-0000-0000-0000-000000000007',
    'approve',
    'Configured owner approval'
  );
  SELECT status INTO v_status FROM public.expense_claims
  WHERE id = 'e4604000-0000-0000-0000-000000000007';
  IF v_result.decision_status <> 'approved' OR v_status <> 'approved' THEN
    RAISE EXCEPTION 'TEST FAIL: configured owner did not complete approval and linked expense claim';
  END IF;
  RAISE NOTICE 'PASS: manager then owner complete the configured chain atomically';
END
$configured_owner_finishes$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000004', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $unauthorized_reject$
BEGIN
  PERFORM public.decide_approval_request(
    'e4603000-0000-0000-0000-000000000001',
    'reject',
    'Unauthorized rejection attempt'
  );
  RAISE EXCEPTION 'TEST FAIL: ordinary staff rejected an approval request';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%Approval blocked:%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: ordinary staff cannot reject approval requests';
END
$unauthorized_reject$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4600000-0000-0000-0000-000000000001', 'role', 'authenticated')::TEXT,
  FALSE
);

-- Direct table writes must not bypass the atomic decision RPC or forge history.
DO $write_guard$
BEGIN
  BEGIN
    UPDATE public.approvals SET status = 'approved'
    WHERE id = 'e4603000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: authenticated client updated approval state directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct approval state updates are denied';
  END;

  BEGIN
    INSERT INTO public.approval_actions (approval_id, step, approver_id, action)
    VALUES (
      'e4603000-0000-0000-0000-000000000001',
      1,
      'e4600000-0000-0000-0000-000000000001',
      'approve'
    );
    RAISE EXCEPTION 'TEST FAIL: authenticated client forged approval history';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct approval audit writes are denied';
  END;

  BEGIN
    DELETE FROM public.approvals WHERE id = 'e4603000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: authenticated client deleted approval history';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct approval deletion is denied';
  END;

  BEGIN
    UPDATE public.approval_requests SET status = 'approved'
    WHERE id = 'e4603000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: authenticated client bypassed the decision RPC through the compatibility view';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: approval compatibility view is read-only';
  END;
END
$write_guard$;

DO $reject_reason$
BEGIN
  PERFORM public.decide_approval_request(
    'e4603000-0000-0000-0000-000000000001',
    'reject',
    'short'
  );
  RAISE EXCEPTION 'TEST FAIL: short approval rejection reason was accepted';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%8 to 1000 characters%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: approval rejection requires a bounded reason';
END
$reject_reason$;

-- A rejection and its audit action must be committed together.
SELECT * FROM public.decide_approval_request(
  'e4603000-0000-0000-0000-000000000001',
  'reject',
  'Regression rejection'
);

RESET ROLE;

DO $assert$
DECLARE
  v_status TEXT;
  v_claim_status TEXT;
  v_action_count INTEGER;
  v_claim_action_count INTEGER;
  v_step INTEGER;
BEGIN
  SELECT status, current_step INTO v_status, v_step
  FROM public.approvals
  WHERE id = 'e4603000-0000-0000-0000-000000000001';

  SELECT status INTO v_claim_status
  FROM public.expense_claims
  WHERE id = 'e4604000-0000-0000-0000-000000000001'
    AND business_id = 'e4602000-0000-0000-0000-000000000001';

  SELECT count(*) INTO v_action_count
  FROM public.approval_actions
  WHERE approval_id = 'e4603000-0000-0000-0000-000000000001'
    AND action = 'reject'
    AND approver_id = 'e4600000-0000-0000-0000-000000000001'
    AND comment = 'Regression rejection';

  SELECT count(*) INTO v_claim_action_count
  FROM public.expense_claim_actions
  WHERE claim_id = 'e4604000-0000-0000-0000-000000000001'
    AND decision = 'rejected'
    AND actor_id = 'e4600000-0000-0000-0000-000000000001';

  IF v_status <> 'rejected' OR v_claim_status <> 'rejected'
     OR v_action_count <> 1 OR v_claim_action_count <> 1 OR v_step <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: approval, linked claim and audit actions did not commit consistently (approval %, claim %, approval actions %, claim actions %, step %)', v_status, v_claim_status, v_action_count, v_claim_action_count, v_step;
  END IF;

  RAISE NOTICE 'PASS: approval, linked expense claim and both audit trails committed atomically';
END
$assert$;

-- Contract guard: approval progression must use configured total_steps rather
-- than the former hard-coded two-step assumption.
DO $contract$
DECLARE
  v_definition TEXT;
BEGIN
  SELECT pg_get_functiondef('public.decide_approval_request(uuid,text,text)'::regprocedure)
  INTO v_definition;

  IF position('total_steps' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: decision function does not respect configured total_steps';
  END IF;
  IF position('approval_actions' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: decision function does not write the audit action';
  END IF;
  RAISE NOTICE 'PASS: approval function is configured-step aware and records audit actions';
END
$contract$;


-- A rule edit after submission must not rewrite an in-flight approval chain.
-- The request snapshots the selected rule and keeps its original two steps.
RESET ROLE;
INSERT INTO public.approvals (
  id, business_id, entity_type, entity_id, requester_id,
  current_step, total_steps, status, amount, description
) VALUES (
  'e4603000-0000-0000-0000-000000000008',
  'e4602000-0000-0000-0000-000000000001',
  'expense',
  'e4604000-0000-0000-0000-000000000008',
  'e4600000-0000-0000-0000-000000000002',
  1, 1, 'pending', 400, 'Approval rule snapshot regression'
);
INSERT INTO public.expense_claims (
  id, business_id, staff_id, amount, description, status, expense_date, approval_id
) VALUES (
  'e4604000-0000-0000-0000-000000000008',
  'e4602000-0000-0000-0000-000000000001',
  'e4600000-0000-0000-0000-000000000002',
  400, 'Approval rule snapshot regression', 'pending', CURRENT_DATE,
  'e4603000-0000-0000-0000-000000000008'
);

DO $snapshot_created$
BEGIN
  IF (SELECT total_steps FROM public.approvals
      WHERE id = 'e4603000-0000-0000-0000-000000000008') <> 2
     OR (SELECT required_approvers_snapshot FROM public.approvals
      WHERE id = 'e4603000-0000-0000-0000-000000000008')
       <> '[{"level":1,"role":"manager"},{"level":2,"role":"owner"}]'::jsonb THEN
    RAISE EXCEPTION 'TEST FAIL: approval request did not snapshot the selected two-step rule';
  END IF;
  RAISE NOTICE 'PASS: approval request captures its selected rule and step count';
END
$snapshot_created$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  json_build_object('sub','e4600000-0000-0000-0000-000000000003','role','authenticated')::TEXT,FALSE);
SELECT * FROM public.decide_approval_request(
  'e4603000-0000-0000-0000-000000000008','approve','Manager review'
);
RESET ROLE;

-- The live rule is now changed to a one-step director rule. This must affect
-- new requests only; the existing request still requires its snapshotted owner.
UPDATE public.approval_rules
SET required_approvers = '[{"level":1,"role":"director"}]'::jsonb
WHERE business_id = 'e4602000-0000-0000-0000-000000000001'
  AND name = 'Step authority regression';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  json_build_object('sub','e4600000-0000-0000-0000-000000000001','role','authenticated')::TEXT,FALSE);
DO $snapshot_queue$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.current_actionable_approval_ids()
    WHERE current_actionable_approval_ids = 'e4603000-0000-0000-0000-000000000008'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: queue did not honor the in-flight approval snapshot after rule edit';
  END IF;
  RAISE NOTICE 'PASS: actionable queue honors the in-flight approval snapshot';
END
$snapshot_queue$;
SELECT * FROM public.decide_approval_request(
  'e4603000-0000-0000-0000-000000000008','approve','Owner final review'
);
RESET ROLE;

DO $snapshot_preserved$
BEGIN
  IF (SELECT status FROM public.approvals
      WHERE id = 'e4603000-0000-0000-0000-000000000008') <> 'approved'
     OR (SELECT current_step FROM public.approvals
      WHERE id = 'e4603000-0000-0000-0000-000000000008') <> 2
     OR (SELECT status FROM public.expense_claims
      WHERE id = 'e4604000-0000-0000-0000-000000000008') <> 'approved'
     OR (SELECT count(*) FROM public.approval_actions
      WHERE approval_id = 'e4603000-0000-0000-0000-000000000008') <> 2
     OR (SELECT required_approvers_snapshot FROM public.approvals
      WHERE id = 'e4603000-0000-0000-0000-000000000008')
       <> '[{"level":1,"role":"manager"},{"level":2,"role":"owner"}]'::jsonb THEN
    RAISE EXCEPTION 'TEST FAIL: editing a rule changed an in-flight approval chain';
  END IF;
  RAISE NOTICE 'PASS: in-flight approval chain remains immutable after rule edit';
END
$snapshot_preserved$;


-- Unconfigured approvals cannot be client-created in a pre-approved or
-- arbitrarily multi-step state.
INSERT INTO public.approvals (
  id, business_id, entity_type, entity_id, requester_id,
  current_step, total_steps, status, amount, description
) VALUES (
  'e4603000-0000-0000-0000-000000000009',
  'e4602000-0000-0000-0000-000000000001',
  'general',
  'e4604000-0000-0000-0000-000000000009',
  'e4600000-0000-0000-0000-000000000002',
  9, 99, 'approved', 9000, 'Safe initial approval state regression'
);
DO $initial_state$
BEGIN
  IF (SELECT status FROM public.approvals
      WHERE id = 'e4603000-0000-0000-0000-000000000009') <> 'pending'
     OR (SELECT current_step FROM public.approvals
      WHERE id = 'e4603000-0000-0000-0000-000000000009') <> 1
     OR (SELECT total_steps FROM public.approvals
      WHERE id = 'e4603000-0000-0000-0000-000000000009') <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: client-controlled approval initial state was accepted';
  END IF;
  RAISE NOTICE 'PASS: new approvals are forced to pending step one';
END
$initial_state$;

ROLLBACK;
