-- Regression coverage for tenant-safe meeting action ownership and promotion.
-- Run after the full migration chain:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_meeting_action_assignment_tenant_guard.sql

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text,
    true
  );
$$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.set_user(uuid) TO authenticated;

INSERT INTO auth.users (id, email) VALUES
  ('d5000000-0000-0000-0000-000000000001', 'meeting-owner-a@tenant.test'),
  ('d5000000-0000-0000-0000-000000000002', 'meeting-staff-a@tenant.test'),
  ('d5000000-0000-0000-0000-000000000003', 'meeting-owner-b@tenant.test'),
  ('d5000000-0000-0000-0000-000000000004', 'meeting-multi-business@tenant.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('d5001000-0000-0000-0000-000000000001', 'Meeting tenant A'),
  ('d5001000-0000-0000-0000-000000000002', 'Meeting tenant B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('d5002000-0000-0000-0000-000000000001', 'Meeting business A', 'd5001000-0000-0000-0000-000000000001'),
  ('d5002000-0000-0000-0000-000000000002', 'Meeting business B', 'd5001000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, member_kind, is_active, active
) VALUES
  ('d5000000-0000-0000-0000-000000000001', 'd5002000-0000-0000-0000-000000000001', 'd5000000-0000-0000-0000-000000000001', 'Owner A', 'Owner A', 'meeting-owner-a@tenant.test', 'owner', 'owner', true, true),
  ('d5000000-0000-0000-0000-000000000002', 'd5002000-0000-0000-0000-000000000001', 'd5000000-0000-0000-0000-000000000002', 'Staff A', 'Staff A', 'meeting-staff-a@tenant.test', 'staff', 'staff', true, true),
  ('d5000000-0000-0000-0000-000000000003', 'd5002000-0000-0000-0000-000000000002', 'd5000000-0000-0000-0000-000000000003', 'Owner B', 'Owner B', 'meeting-owner-b@tenant.test', 'owner', 'owner', true, true),
  -- This identity is deliberately staff in A and owner in B. The SQL must
  -- attribute decisions/tasks to its B membership, not get_current_staff()'s
  -- arbitrary first membership.
  ('d5000000-0000-0000-0000-000000000005', 'd5002000-0000-0000-0000-000000000001', 'd5000000-0000-0000-0000-000000000004', 'Multi Staff A', 'Multi Staff A', 'multi-a@tenant.test', 'staff', 'staff', true, true),
  ('d5000000-0000-0000-0000-000000000006', 'd5002000-0000-0000-0000-000000000002', 'd5000000-0000-0000-0000-000000000004', 'Multi Owner B', 'Multi Owner B', 'multi-b@tenant.test', 'owner', 'owner', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.meetings (
  id, business_id, staff_id, title, date, start_time, status
) VALUES (
  'd5003000-0000-0000-0000-000000000001',
  'd5002000-0000-0000-0000-000000000001',
  'd5000000-0000-0000-0000-000000000001',
  'Meeting action tenant guard regression',
  CURRENT_DATE, TIME '10:00', 'completed'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.meetings (
  id, business_id, staff_id, title, date, start_time, status
) VALUES (
  'd5003000-0000-0000-0000-000000000002',
  'd5002000-0000-0000-0000-000000000002',
  'd5000000-0000-0000-0000-000000000003',
  'Multi-business meeting B',
  CURRENT_DATE, TIME '11:00', 'completed'
)
ON CONFLICT (id) DO NOTHING;

-- Visibility fixtures: staff A is not the host of the private meeting, but is
-- an invited participant in the participant-only meeting.
INSERT INTO public.meetings (
  id, business_id, staff_id, created_by, title, date, start_time, status, visibility
) VALUES
  ('d5003000-0000-0000-0000-000000000003',
   'd5002000-0000-0000-0000-000000000001',
   'd5000000-0000-0000-0000-000000000001',
   'd5000000-0000-0000-0000-000000000001',
   'Private meeting visibility regression', CURRENT_DATE, TIME '12:00', 'completed', 'private'),
  ('d5003000-0000-0000-0000-000000000004',
   'd5002000-0000-0000-0000-000000000001',
   'd5000000-0000-0000-0000-000000000001',
   'd5000000-0000-0000-0000-000000000001',
   'Participant meeting visibility regression', CURRENT_DATE, TIME '13:00', 'completed', 'participants')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.meeting_participants (meeting_id, user_id, staff_id, role, status)
VALUES (
  'd5003000-0000-0000-0000-000000000004',
  'd5000000-0000-0000-0000-000000000002',
  'd5000000-0000-0000-0000-000000000002',
  'participant',
  'invited'
)
ON CONFLICT DO NOTHING;

INSERT INTO public.meeting_actions (
  id, business_id, meeting_id, action_text, status
) VALUES (
  'd5004000-0000-0000-0000-000000000001',
  'd5002000-0000-0000-0000-000000000001',
  'd5003000-0000-0000-0000-000000000003',
  'Private meeting action',
  'open'
)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('d5000000-0000-0000-0000-000000000001');

DO $test$
DECLARE
  v_action_id uuid;
  v_task_id uuid;
  v_task_id_again uuid;
  v_task_count integer;
  v_denied boolean := false;
BEGIN
  -- A business-A actor cannot assign a meeting action to a business-B staffer.
  BEGIN
    PERFORM public.save_meeting_action(
      'd5003000-0000-0000-0000-000000000001',
      'Must reject cross-tenant owner',
      'd5000000-0000-0000-0000-000000000003',
      CURRENT_DATE + 3,
      'high'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: save_meeting_action accepted a cross-tenant assignee';
  END IF;
  RAISE NOTICE 'PASS: cross-tenant meeting action assignment is denied';

  -- Valid owner, due date and priority persist on the meeting action.
  v_action_id := public.save_meeting_action(
    'd5003000-0000-0000-0000-000000000001',
    'Prepare the customer proposal',
    'd5000000-0000-0000-0000-000000000002',
    CURRENT_DATE + 5,
    'urgent'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.meeting_actions
     WHERE id = v_action_id
       AND business_id = 'd5002000-0000-0000-0000-000000000001'
       AND assignee_id = 'd5000000-0000-0000-0000-000000000002'
       AND due_date = CURRENT_DATE + 5
       AND priority = 'urgent'
       AND status = 'open'
  ) THEN
    RAISE EXCEPTION 'FAIL: meeting action did not persist its owner, due date, priority and open state';
  END IF;
  RAISE NOTICE 'PASS: owner, due date and priority persist';

  -- Even task promotion cannot be used to assign work across tenants.
  v_denied := false;
  BEGIN
    PERFORM public.create_action_task(
      v_action_id, 'Cross-tenant task assignment',
      'd5000000-0000-0000-0000-000000000003',
      CURRENT_DATE + 5, 'urgent'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: create_action_task accepted a cross-tenant assignee';
  END IF;
  RAISE NOTICE 'PASS: cross-tenant task assignment is denied';

  -- Promotion is a single task, and repeated requests return the same task id.
  v_task_id := public.create_action_task(
    v_action_id, 'Prepare the customer proposal',
    'd5000000-0000-0000-0000-000000000002',
    CURRENT_DATE + 5, 'urgent'
  );
  v_task_id_again := public.create_action_task(
    v_action_id, 'Prepare the customer proposal',
    'd5000000-0000-0000-0000-000000000002',
    CURRENT_DATE + 5, 'urgent'
  );

  IF v_task_id IS NULL OR v_task_id_again IS DISTINCT FROM v_task_id THEN
    RAISE EXCEPTION 'FAIL: repeated promotion did not return the original task';
  END IF;

  SELECT count(*) INTO v_task_count
    FROM public.tasks
   WHERE id = v_task_id
     AND business_id = 'd5002000-0000-0000-0000-000000000001'
     AND assignee_id = 'd5000000-0000-0000-0000-000000000002'
     AND due_date = CURRENT_DATE + 5
     AND priority = 'urgent';

  IF v_task_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: expected exactly one correctly assigned task, found %', v_task_count;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.meeting_actions
     WHERE id = v_action_id
       AND task_id = v_task_id
       AND status = 'in_progress'
  ) THEN
    RAISE EXCEPTION 'FAIL: task is not linked back to its meeting action';
  END IF;

  RAISE NOTICE 'PASS: task promotion is idempotent and linked to the source action';
END
$test$;

-- A same-business member cannot write to a private meeting, but an invited
-- participant can contribute to a participant-only meeting.
SELECT tests.set_user('d5000000-0000-0000-0000-000000000002');

DO $visibility$
DECLARE
  v_denied boolean := false;
  v_action_id uuid;
  v_task_id uuid;
BEGIN
  BEGIN
    PERFORM public.save_meeting_decision(
      'd5003000-0000-0000-0000-000000000003',
      'Unauthorized private decision',
      NULL,
      'decided'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: non-host business member wrote a private meeting decision';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.save_meeting_action(
      'd5003000-0000-0000-0000-000000000003',
      'Unauthorized private action',
      NULL,
      NULL,
      'medium'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: non-host business member wrote a private meeting action';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.create_action_task(
      'd5004000-0000-0000-0000-000000000001',
      'Unauthorized private task',
      NULL,
      NULL,
      'medium'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: non-host business member promoted a private meeting action';
  END IF;

  v_action_id := public.save_meeting_action(
    'd5003000-0000-0000-0000-000000000004',
    'Participant-owned action',
    'd5000000-0000-0000-0000-000000000002',
    CURRENT_DATE + 1,
    'medium'
  );
  v_task_id := public.create_action_task(
    v_action_id,
    'Participant-owned action task',
    'd5000000-0000-0000-0000-000000000002',
    CURRENT_DATE + 1,
    'medium'
  );
  IF v_task_id IS NULL THEN
    RAISE EXCEPTION 'FAIL: authorized participant could not promote a meeting action';
  END IF;
END
$visibility$;

-- Multi-business actor: target-business staff identity must drive both the
-- decision attribution and action/task writes, independent of home membership.
SELECT tests.set_user('d5000000-0000-0000-0000-000000000004');

DO $multi_business$
DECLARE
  v_decision_id uuid;
  v_created_meeting_id uuid;
  v_action_id uuid;
  v_task_id uuid;
  v_denied boolean := false;
BEGIN
  SELECT created.meeting_id INTO v_created_meeting_id
  FROM public.create_meeting(
    'd5002000-0000-0000-0000-000000000002',
    'Created in selected subsidiary',
    NOW(),
    NOW() + INTERVAL '1 hour',
    'internal',
    'business',
    'Active-business actor test',
    'd5000000-0000-0000-0000-000000000006',
    NULL
  ) AS created;

  IF NOT EXISTS (
    SELECT 1 FROM public.meetings
    WHERE id = v_created_meeting_id
      AND business_id = 'd5002000-0000-0000-0000-000000000002'
      AND staff_id = 'd5000000-0000-0000-0000-000000000006'
      AND created_by = 'd5000000-0000-0000-0000-000000000006'
  ) THEN
    RAISE EXCEPTION 'FAIL: create_meeting did not attribute the meeting to the target-business actor';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.create_meeting(
      'd5002000-0000-0000-0000-000000000002',
      'Spoofed creator must fail',
      NOW(),
      NOW() + INTERVAL '1 hour',
      'internal',
      'business',
      NULL,
      'd5000000-0000-0000-0000-000000000005',
      NULL
    );
    RAISE EXCEPTION 'FAIL: create_meeting accepted a creator from another business';
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: create_meeting accepted a creator from another business';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.create_meeting(
      'd5002000-0000-0000-0000-000000000002',
      'Spoofed 8-arg creator must fail',
      NOW(),
      NOW() + INTERVAL '1 hour',
      'internal',
      'business',
      NULL,
      'd5000000-0000-0000-0000-000000000005'
    );
    RAISE EXCEPTION 'FAIL: 8-arg create_meeting accepted a creator from another business';
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: 8-arg create_meeting accepted a creator from another business';
  END IF;

  v_decision_id := public.save_meeting_decision(
    'd5003000-0000-0000-0000-000000000002',
    'Approve the subsidiary launch',
    'Approved by the subsidiary owner',
    'decided'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.meeting_decisions
    WHERE id = v_decision_id
      AND business_id = 'd5002000-0000-0000-0000-000000000002'
      AND decided_by = 'd5000000-0000-0000-0000-000000000006'
  ) THEN
    RAISE EXCEPTION 'FAIL: decision attribution used the wrong business membership';
  END IF;

  v_action_id := public.save_meeting_action(
    'd5003000-0000-0000-0000-000000000002',
    'Prepare subsidiary launch pack',
    'd5000000-0000-0000-0000-000000000006',
    CURRENT_DATE + 2,
    'high'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.meeting_actions
    WHERE id = v_action_id
      AND business_id = 'd5002000-0000-0000-0000-000000000002'
  ) THEN
    RAISE EXCEPTION 'FAIL: action was not saved in the selected business';
  END IF;

  v_task_id := public.create_action_task(
    v_action_id,
    'Prepare subsidiary launch pack',
    'd5000000-0000-0000-0000-000000000006',
    CURRENT_DATE + 2,
    'high'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.tasks
    WHERE id = v_task_id
      AND business_id = 'd5002000-0000-0000-0000-000000000002'
      AND created_by = 'd5000000-0000-0000-0000-000000000006'
  ) THEN
    RAISE EXCEPTION 'FAIL: promoted task used the wrong business or actor identity';
  END IF;
END
$multi_business$;


ROLLBACK;
