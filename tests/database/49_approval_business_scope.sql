-- Multi-business HR/finance approval authorization regression.
-- The approver role must be resolved from the business owning the request or
-- claim, not from an arbitrary first staff row.

BEGIN;

DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;

  INSERT INTO public.organizations (id, name)
  VALUES ('e7000000-0000-7000-8000-000000000001', 'Approval Scope Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e7000000-0000-7000-8000-000000000002', 'Approval Scope A', 'e7000000-0000-7000-8000-000000000001'),
    ('e7000000-0000-7000-8000-000000000003', 'Approval Scope B', 'e7000000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e7000000-0000-7000-8000-000000000004', 'approval-actor@probe.test'),
    ('e7000000-0000-7000-8000-000000000005', 'approval-target@probe.test'),
    ('e7000000-0000-7000-8000-000000000006', 'approval-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    -- Insert the lower-privilege membership first to expose the old LIMIT 1.
    ('e7000000-0000-7000-8000-000000000007', 'e7000000-0000-7000-8000-000000000002',
     'e7000000-0000-7000-8000-000000000004', 'Actor A', 'Actor A', 'actor.a@probe.test', 'staff', 'staff', true, true),
    ('e7000000-0000-7000-8000-000000000008', 'e7000000-0000-7000-8000-000000000003',
     'e7000000-0000-7000-8000-000000000004', 'Actor B', 'Actor B', 'actor.b@probe.test', 'manager', 'staff', true, true),
    ('e7000000-0000-7000-8000-000000000009', 'e7000000-0000-7000-8000-000000000003',
     'e7000000-0000-7000-8000-000000000005', 'Target B', 'Target B', 'target.b@probe.test', 'staff', 'staff', true, true),
    ('e7000000-0000-7000-8000-000000000010', 'e7000000-0000-7000-8000-000000000002',
     'e7000000-0000-7000-8000-000000000006', 'Foreign A', 'Foreign A', 'foreign.a@probe.test', 'manager', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leave_types (id, business_id, name, days_per_year, is_paid, is_active)
  VALUES ('e7000000-0000-7000-8000-000000000011',
          'e7000000-0000-7000-8000-000000000003',
          'Annual Leave', 20, true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leave_balances (id, staff_id, leave_type_id, year, total_days, used_days, pending_days)
  VALUES ('e7000000-0000-7000-8000-000000000012',
          'e7000000-0000-7000-8000-000000000009',
          'e7000000-0000-7000-8000-000000000011',
          EXTRACT(YEAR FROM current_date)::integer, 20, 0, 2)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leave_requests (
    id, business_id, staff_id, leave_type_id, start_date, end_date,
    total_days, reason, status
  ) VALUES (
    'e7000000-0000-7000-8000-000000000013',
    'e7000000-0000-7000-8000-000000000003',
    'e7000000-0000-7000-8000-000000000009',
    'e7000000-0000-7000-8000-000000000011',
    current_date + 10, current_date + 11, 2, 'approval scope probe', 'pending'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.expense_claims (
    id, business_id, staff_id, amount, description, expense_date, status
  ) VALUES (
    'e7000000-0000-7000-8000-000000000014',
    'e7000000-0000-7000-8000-000000000003',
    'e7000000-0000-7000-8000-000000000009',
    500, 'approval scope probe', current_date, 'pending'
  )
  ON CONFLICT (id) DO NOTHING;

  -- Existing subsidiary meeting used to prove organization membership alone
  -- cannot join or administer a business-scoped meeting.
  INSERT INTO public.meetings (
    id, business_id, staff_id, title, date, start_time, end_time, status
  ) VALUES (
    'e7000000-0000-7000-8000-000000000019',
    'e7000000-0000-7000-8000-000000000003',
    'e7000000-0000-7000-8000-000000000009',
    'Organization actor scope probe',
    current_date + 1, time '10:00', time '11:00', 'scheduled'
  )
  ON CONFLICT (id) DO NOTHING;

  -- Payroll rows contain salary and bank-detail fields; group-only actors
  -- must not see or mutate either the run header or its employee line.
  INSERT INTO public.payroll_runs (
    id, business_id, period_start, period_end, status
  ) VALUES (
    'e7000000-0000-7000-8000-000000000020',
    'e7000000-0000-7000-8000-000000000003',
    current_date, current_date + 30, 'draft'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.payroll_items (
    id, payroll_run_id, staff_id, basic_salary
  ) VALUES (
    'e7000000-0000-7000-8000-000000000021',
    'e7000000-0000-7000-8000-000000000020',
    'e7000000-0000-7000-8000-000000000009',
    100000
  )
  ON CONFLICT (id) DO NOTHING;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
END
$fixture$;

DO $contract$
DECLARE
  v_leave text;
  v_expense text;
BEGIN
  SELECT pg_get_functiondef('public.transition_leave_request(uuid,text,text)'::regprocedure) INTO v_leave;
  SELECT pg_get_functiondef('public.approve_expense_claim(uuid,uuid,text)'::regprocedure) INTO v_expense;

  IF position('V_REQUEST.BUSINESS_ID IS DISTINCT FROM V_OWNER.BUSINESS_ID' IN upper(v_leave)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_leave)) = 0
     OR position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_expense)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_expense)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: active approval RPCs are not target-business scoped';
  END IF;

  IF to_regprocedure('public.approve_leave_request(uuid,uuid,text)') IS NOT NULL
     AND has_function_privilege(
       'authenticated',
       'public.approve_leave_request(uuid,uuid,text)',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'TEST FAIL: legacy leave approval RPC remains executable by authenticated';
  END IF;
END
$contract$;

-- Positive: manager in B can approve B's leave even though the same identity
-- is ordinary staff in A; expense approval remains owner/admin only.
DO $positive$
DECLARE
  v_leave_status text;
  v_leave_approver uuid;
  v_expense_status text;
  v_expense_approver uuid;
  v_used_days numeric;
  v_pending_days numeric;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e7000000-0000-7000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  PERFORM public.transition_leave_request(
    'e7000000-0000-7000-8000-000000000013',
    'approve',
    'approved in target business'
  );

  SELECT status, approved_by INTO v_leave_status, v_leave_approver
  FROM public.leave_requests
  WHERE id = 'e7000000-0000-7000-8000-000000000013';

  SELECT used_days, pending_days INTO v_used_days, v_pending_days
  FROM public.leave_balances
  WHERE id = 'e7000000-0000-7000-8000-000000000012';

  IF v_leave_status IS DISTINCT FROM 'approved'
     OR v_leave_approver IS DISTINCT FROM 'e7000000-0000-7000-8000-000000000008'
     OR v_used_days IS DISTINCT FROM 2
     OR v_pending_days IS DISTINCT FROM 0 THEN
    RAISE EXCEPTION 'TEST FAIL: target-business leave approval or balance update did not persist';
  END IF;

  -- The role matrix grants managers leave.approve but not expenses.approve.
  -- A manager in B must not gain expense approval merely because the newer
  -- multi-business RPC correctly resolves that manager membership.
  BEGIN
    PERFORM public.approve_expense_claim(
      'e7000000-0000-7000-8000-000000000014',
      'e7000000-0000-7000-8000-000000000008',
      'manager must not approve expense'
    );
    RAISE EXCEPTION 'TEST FAIL: manager unexpectedly approved an expense claim';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: manager cannot approve expense claims in target business';
  END;

  SELECT status, approved_by INTO v_expense_status, v_expense_approver
  FROM public.expense_claims
  WHERE id = 'e7000000-0000-7000-8000-000000000014';

  IF v_expense_status IS DISTINCT FROM 'pending'
     OR v_expense_approver IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: denied manager expense approval changed the claim';
  END IF;
END
$positive$;

-- Negative: a manager who belongs only to A cannot approve B's leave or expense.
DO $negative$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e7000000-0000-7000-8000-000000000006', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    PERFORM public.transition_leave_request(
      'e7000000-0000-7000-8000-000000000013',
      'approve',
      'foreign approval'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user unexpectedly approved leave in business B';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: cross-business leave approval is denied';
  END;

  BEGIN
    PERFORM public.approve_expense_claim(
      'e7000000-0000-7000-8000-000000000014',
      'e7000000-0000-7000-8000-000000000010',
      'foreign approval'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user unexpectedly approved expense in business B';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: cross-business expense approval is denied';
  END;
END
$negative$;


-- Organization membership is workspace scope, not an implicit HR/finance
-- actor. Until an action-specific group-role contract is approved, group
-- administrators without a direct active staff row in the target business
-- must not be attributed as subsidiary approvers.
DO $organization_actor_negative$
DECLARE
  v_actor uuid;
BEGIN
  INSERT INTO public.organizations (id, name)
  VALUES ('e7000000-0000-7000-8000-000000000018', 'Foreign Approval Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e7000000-0000-7000-8000-000000000015', 'group-admin-local@probe.test'),
    ('e7000000-0000-7000-8000-000000000016', 'group-admin-foreign@probe.test'),
    ('e7000000-0000-7000-8000-000000000017', 'group-admin-inactive@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organization_memberships (organization_id, user_id, role, is_active)
  VALUES
    ('e7000000-0000-7000-8000-000000000001',
     'e7000000-0000-7000-8000-000000000015', 'group_admin', true),
    ('e7000000-0000-7000-8000-000000000018',
     'e7000000-0000-7000-8000-000000000016', 'group_admin', true),
    ('e7000000-0000-7000-8000-000000000001',
     'e7000000-0000-7000-8000-000000000017', 'group_admin', false)
  ON CONFLICT (organization_id, user_id) DO UPDATE
    SET role = EXCLUDED.role, is_active = EXCLUDED.is_active;

  FOREACH v_actor IN ARRAY ARRAY[
    'e7000000-0000-7000-8000-000000000015'::uuid,
    'e7000000-0000-7000-8000-000000000016'::uuid,
    'e7000000-0000-7000-8000-000000000017'::uuid
  ] LOOP
    PERFORM set_config(
      'request.jwt.claims',
      json_build_object('sub', v_actor, 'role', 'authenticated')::text,
      false
    );

    BEGIN
      PERFORM public.transition_leave_request(
        'e7000000-0000-7000-8000-000000000013',
        'approve',
        'organization membership alone must not approve'
      );
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % approved subsidiary leave', v_actor;
    EXCEPTION
      WHEN SQLSTATE '42501' THEN
        RAISE NOTICE 'PASS: organization-only actor % denied leave approval', v_actor;
    END;

    BEGIN
      PERFORM public.approve_expense_claim(
        'e7000000-0000-7000-8000-000000000014',
        NULL,
        'organization membership alone must not approve'
      );
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % approved subsidiary expense', v_actor;
    EXCEPTION
      WHEN SQLSTATE '42501' THEN
        RAISE NOTICE 'PASS: organization-only actor % denied expense approval', v_actor;
    END;

    -- Meeting lifecycle RPCs must also resolve a direct active staff actor in
    -- the meeting's business. The current contract reports these denials as
    -- P0001 ("Not authorized..."), so assert both the SQLSTATE and message.
    BEGIN
      PERFORM * FROM public.create_meeting(
        'e7000000-0000-7000-8000-000000000003',
        'Unauthorized organization meeting',
        now(), now() + interval '1 hour',
        'internal', 'business', NULL, NULL
      );
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % created a subsidiary meeting', v_actor;
    EXCEPTION
      WHEN SQLSTATE 'P0001' THEN
        IF SQLERRM <> 'Not authorized to create meetings for this business' THEN
          RAISE;
        END IF;
        RAISE NOTICE 'PASS: organization-only actor % denied meeting creation', v_actor;
    END;

    BEGIN
      PERFORM * FROM public.join_meeting(
        'e7000000-0000-7000-8000-000000000019',
        NULL
      );
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % joined a subsidiary meeting', v_actor;
    EXCEPTION
      WHEN SQLSTATE 'P0001' THEN
        IF SQLERRM <> 'Not authorized to join this meeting' THEN
          RAISE;
        END IF;
        RAISE NOTICE 'PASS: organization-only actor % denied meeting join', v_actor;
    END;

    BEGIN
      PERFORM public.end_meeting(
        'e7000000-0000-7000-8000-000000000019'
      );
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % ended a subsidiary meeting', v_actor;
    EXCEPTION
      WHEN SQLSTATE 'P0001' THEN
        IF SQLERRM <> 'Not authorized to end this meeting' THEN
          RAISE;
        END IF;
        RAISE NOTICE 'PASS: organization-only actor % denied meeting end', v_actor;
    END;
  END LOOP;
END
$organization_actor_negative$;

-- Exercise actual RLS as authenticated (not as the test owner). Payroll
-- tables contain compensation and bank details, so organization visibility
-- must not grant subsidiary payroll access.
SET LOCAL ROLE authenticated;
DO $payroll_rls_negative$
DECLARE
  v_actor uuid;
  v_visible integer;
BEGIN
  IF NOT has_table_privilege('authenticated', 'public.payroll_runs', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.payroll_items', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.payroll_runs', 'INSERT') THEN
    RAISE EXCEPTION 'TEST BLOCKED: required payroll SELECT/parent INSERT grants missing; payroll RLS not exercised';
  END IF;
  IF has_table_privilege('authenticated', 'public.payroll_items', 'INSERT') THEN
    RAISE EXCEPTION 'TEST FAIL: direct payroll_items INSERT privilege was not revoked';
  END IF;

  FOREACH v_actor IN ARRAY ARRAY[
    'e7000000-0000-7000-8000-000000000015'::uuid,
    'e7000000-0000-7000-8000-000000000016'::uuid,
    'e7000000-0000-7000-8000-000000000017'::uuid
  ] LOOP
    PERFORM set_config(
      'request.jwt.claims',
      json_build_object('sub', v_actor, 'role', 'authenticated')::text,
      false
    );

    SELECT count(*) INTO v_visible
    FROM public.payroll_runs
    WHERE id = 'e7000000-0000-7000-8000-000000000020';
    IF v_visible <> 0 THEN
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % can read subsidiary payroll run', v_actor;
    END IF;

    SELECT count(*) INTO v_visible
    FROM public.payroll_items
    WHERE payroll_run_id = 'e7000000-0000-7000-8000-000000000020';
    IF v_visible <> 0 THEN
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % can read subsidiary payroll lines', v_actor;
    END IF;

    BEGIN
      PERFORM public.add_payroll_item(
        'e7000000-0000-7000-8000-000000000020',
        'e7000000-0000-7000-8000-000000000009',
        100000
      );
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % added a subsidiary payroll item', v_actor;
    EXCEPTION
      WHEN SQLSTATE '42501' THEN
        RAISE NOTICE 'PASS: organization-only actor % denied payroll item RPC', v_actor;
    END;

    BEGIN
      PERFORM public.transition_payroll_run(
        'e7000000-0000-7000-8000-000000000020',
        'calculate',
        NULL
      );
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % transitioned a subsidiary payroll run', v_actor;
    EXCEPTION
      WHEN SQLSTATE '42501' THEN
        RAISE NOTICE 'PASS: organization-only actor % denied payroll transition RPC', v_actor;
    END;

    BEGIN
      INSERT INTO public.payroll_runs (
        id, business_id, period_start, period_end, status
      ) VALUES (
        gen_random_uuid(), 'e7000000-0000-7000-8000-000000000003',
        current_date, current_date + 30, 'draft'
      );
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % created subsidiary payroll run', v_actor;
    EXCEPTION
      WHEN SQLSTATE '42501' THEN
        RAISE NOTICE 'PASS: organization-only actor % denied payroll-run insert', v_actor;
    END;

    BEGIN
      INSERT INTO public.payroll_items (
        id, payroll_run_id, staff_id, basic_salary
      ) VALUES (
        gen_random_uuid(),
        'e7000000-0000-7000-8000-000000000020',
        'e7000000-0000-7000-8000-000000000009',
        100000
      );
      RAISE EXCEPTION 'TEST FAIL: organization-only actor % created subsidiary payroll line', v_actor;
    EXCEPTION
      WHEN SQLSTATE '42501' THEN
        RAISE NOTICE 'PASS: organization-only actor % denied payroll-line insert', v_actor;
    END;
  END LOOP;
END
$payroll_rls_negative$;
RESET ROLE;

ROLLBACK;
