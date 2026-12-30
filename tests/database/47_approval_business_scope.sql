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

  INSERT INTO public.leave_types (id, business_id, name, code, days_per_year, is_paid, is_active)
  VALUES ('e7000000-0000-7000-8000-000000000011',
          'e7000000-0000-7000-8000-000000000003',
          'Annual Leave', 'annual', 20, true, true)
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
  v_leave_config text[];
  v_expense_config text[];
BEGIN
  SELECT pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure) INTO v_leave;
  SELECT pg_get_functiondef('public.approve_expense_claim(uuid,uuid,text)'::regprocedure) INTO v_expense;
  SELECT p.proconfig INTO v_leave_config
  FROM pg_proc p WHERE p.oid = 'public.approve_leave_request(uuid,uuid,text)'::regprocedure;
  SELECT p.proconfig INTO v_expense_config
  FROM pg_proc p WHERE p.oid = 'public.approve_expense_claim(uuid,uuid,text)'::regprocedure;

  IF position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_leave)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_leave)) = 0
     OR position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_expense)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_expense)) = 0
     OR v_leave_config IS NULL OR NOT ('search_path=""' = ANY(v_leave_config))
     OR v_expense_config IS NULL OR NOT ('search_path=""' = ANY(v_expense_config)) THEN
    RAISE EXCEPTION 'TEST FAIL: approval actor resolution is not target-business scoped';
  END IF;
END
$contract$;

DO $privileges$
BEGIN
  IF NOT has_function_privilege('authenticated', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.approve_expense_claim(uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.approve_expense_claim(uuid,uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.approve_expense_claim(uuid,uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: approval RPC grants must preserve authenticated and service_role while denying anon';
  END IF;
END
$privileges$;

-- Positive: manager in B can approve B's leave and expense even though the
-- same identity is ordinary staff in A.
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

  PERFORM public.approve_leave_request(
    'e7000000-0000-7000-8000-000000000013',
    'e7000000-0000-7000-8000-000000000008',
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

  PERFORM public.approve_expense_claim(
    'e7000000-0000-7000-8000-000000000014',
    'e7000000-0000-7000-8000-000000000008',
    'approved in target business'
  );

  SELECT status, approved_by INTO v_expense_status, v_expense_approver
  FROM public.expense_claims
  WHERE id = 'e7000000-0000-7000-8000-000000000014';

  IF v_expense_status IS DISTINCT FROM 'approved'
     OR v_expense_approver IS DISTINCT FROM 'e7000000-0000-7000-8000-000000000008' THEN
    RAISE EXCEPTION 'TEST FAIL: target-business expense approval did not persist';
  END IF;
END
$positive$;

-- Negative: a manager who belongs only to A cannot approve B's rows.
DO $negative$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e7000000-0000-7000-8000-000000000006', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    PERFORM public.approve_leave_request(
      'e7000000-0000-7000-8000-000000000013',
      'e7000000-0000-7000-8000-000000000010',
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

-- service_role is permitted to invoke the RPC, but a backend call without an
-- authenticated user subject must not acquire approval authority from that
-- database role alone. This is the supported fail-closed contract.
SET LOCAL ROLE service_role;
DO $service_role_without_user$
BEGIN
  PERFORM set_config('request.jwt.claims', json_build_object('role', 'service_role')::text, false);

  BEGIN
    PERFORM public.approve_leave_request(
      'e7000000-0000-7000-8000-000000000013',
      'e7000000-0000-7000-8000-000000000008',
      'service role without user'
    );
    RAISE EXCEPTION 'TEST FAIL: service_role without a user subject approved leave';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: service_role without user subject cannot approve leave';
  END;

  BEGIN
    PERFORM public.approve_expense_claim(
      'e7000000-0000-7000-8000-000000000014',
      'e7000000-0000-7000-8000-000000000008',
      'service role without user'
    );
    RAISE EXCEPTION 'TEST FAIL: service_role without a user subject approved expense';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: service_role without user subject cannot approve expense';
  END;
END
$service_role_without_user$;
RESET ROLE;

ROLLBACK;
