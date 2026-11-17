-- Leave approval/rejection atomicity, tenant authority, and RPC privilege regression.
BEGIN;

DO $fixture$
DECLARE
  t record;
BEGIN
  FOR t IN
    SELECT tg.tgname
    FROM pg_trigger tg
    JOIN pg_class c ON c.oid = tg.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'businesses'
      AND NOT tg.tgisinternal AND tg.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', t.tgname);
  END LOOP;

  INSERT INTO public.organizations (id, name)
  VALUES ('e6200000-0000-7000-8000-000000000001', 'Leave Atomicity Org')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id)
  VALUES ('e6200000-0000-7000-8000-000000000002', 'Leave Atomicity Business',
          'e6200000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, email) VALUES
    ('e6200000-0000-7000-8000-000000000003', 'leave-manager@probe.test'),
    ('e6200000-0000-7000-8000-000000000004', 'leave-employee@probe.test')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff
    (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    ('e6200000-0000-7000-8000-000000000005',
     'e6200000-0000-7000-8000-000000000002',
     'e6200000-0000-7000-8000-000000000003',
     'Leave Manager', 'Leave Manager', 'leave-manager@probe.test', 'manager', 'staff', true, true),
    ('e6200000-0000-7000-8000-000000000006',
     'e6200000-0000-7000-8000-000000000002',
     'e6200000-0000-7000-8000-000000000004',
     'Leave Employee', 'Leave Employee', 'leave-employee@probe.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.leave_types (id, business_id, name, code, days_per_year, is_paid, is_active)
  VALUES ('e6200000-0000-7000-8000-000000000007',
          'e6200000-0000-7000-8000-000000000002',
          'Annual Leave', 'ANNUAL', 20, true, true)
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.leave_balances
    (id, staff_id, leave_type_id, year, total_days, used_days, pending_days)
  VALUES
    ('e6200000-0000-7000-8000-000000000008',
     'e6200000-0000-7000-8000-000000000006',
     'e6200000-0000-7000-8000-000000000007',
     EXTRACT(YEAR FROM CURRENT_DATE)::integer, 20, 0, 2)
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.leave_requests
    (id, business_id, staff_id, leave_type_id, start_date, end_date, total_days, reason, status)
  VALUES
    ('e6200000-0000-7000-8000-000000000009',
     'e6200000-0000-7000-8000-000000000002',
     'e6200000-0000-7000-8000-000000000006',
     'e6200000-0000-7000-8000-000000000007',
     CURRENT_DATE + 10, CURRENT_DATE + 11, 2, 'approve regression', 'pending'),
    ('e6200000-0000-7000-8000-000000000010',
     'e6200000-0000-7000-8000-000000000002',
     'e6200000-0000-7000-8000-000000000006',
     'e6200000-0000-7000-8000-000000000007',
     CURRENT_DATE + 20, CURRENT_DATE + 20, 1, 'reject regression', 'pending')
  ON CONFLICT (id) DO NOTHING;

  FOR t IN
    SELECT tg.tgname
    FROM pg_trigger tg
    JOIN pg_class c ON c.oid = tg.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'businesses'
      AND NOT tg.tgisinternal AND tg.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', t.tgname);
  END LOOP;
END
$fixture$;

DO $contract$
DECLARE
  v_config text[];
  v_def text;
BEGIN
  SELECT proconfig INTO v_config
  FROM pg_proc WHERE oid = 'public.approve_leave_request(uuid,uuid,text)'::regprocedure;
  IF NOT (COALESCE(v_config, '{}'::text[]) @> ARRAY['search_path=pg_catalog, public, pg_temp']) THEN
    RAISE EXCEPTION 'FAIL: approve_leave_request search_path is not pinned';
  END IF;
  SELECT proconfig INTO v_config
  FROM pg_proc WHERE oid = 'public.reject_leave_request(uuid,uuid,text)'::regprocedure;
  IF NOT (COALESCE(v_config, '{}'::text[]) @> ARRAY['search_path=pg_catalog, public, pg_temp']) THEN
    RAISE EXCEPTION 'FAIL: reject_leave_request search_path is not pinned';
  END IF;
  IF has_function_privilege('anon', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.reject_leave_request(uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.update_leave_balance(uuid,uuid,numeric,text)', 'EXECUTE')
     OR has_function_privilege('PUBLIC', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anonymous/PUBLIC or browser access remains on retired balance mutator';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.approve_leave_request(uuid,uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.reject_leave_request(uuid,uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.update_leave_balance(uuid,uuid,numeric,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: intended leave RPC grants are missing';
  END IF;
  SELECT pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure) INTO v_def;
  IF position('V_REQUEST.STAFF_ID = V_ACTOR.ID' IN upper(v_def)) = 0 THEN
    RAISE EXCEPTION 'FAIL: leave self-approval guard is missing';
  END IF;
END
$contract$;

-- The employee balance and request status must commit together.
DO $behavior$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_used numeric;
  v_pending numeric;
  v_denied boolean := false;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6200000-0000-7000-8000-000000000003', 'role', 'authenticated')::text,
    false
  );
  SET LOCAL ROLE authenticated;

  -- Positive approval: same-business manager, not the requester.
  PERFORM public.approve_leave_request(
    'e6200000-0000-7000-8000-000000000009',
    'e6200000-0000-7000-8000-000000000005',
    'approved'
  );
  SELECT * INTO v_request FROM public.leave_requests
  WHERE id = 'e6200000-0000-7000-8000-000000000009';
  SELECT used_days, pending_days INTO v_used, v_pending
  FROM public.leave_balances
  WHERE id = 'e6200000-0000-7000-8000-000000000008';
  IF v_request.status <> 'approved'
     OR v_request.approved_by <> 'e6200000-0000-7000-8000-000000000005'
     OR v_used <> 2 OR v_pending <> 0 THEN
    RAISE EXCEPTION 'FAIL: approval and employee balance were not committed atomically';
  END IF;

  -- Rejection also removes pending days in the same transaction.
  PERFORM public.reject_leave_request(
    'e6200000-0000-7000-8000-000000000010',
    'e6200000-0000-7000-8000-000000000005',
    'Please choose another date.'
  );
  SELECT * INTO v_request FROM public.leave_requests
  WHERE id = 'e6200000-0000-7000-8000-000000000010';
  SELECT pending_days INTO v_pending
  FROM public.leave_balances
  WHERE id = 'e6200000-0000-7000-8000-000000000008';
  IF v_request.status <> 'rejected'
     OR v_request.rejection_reason <> 'Please choose another date.'
     OR v_request.approved_by <> 'e6200000-0000-7000-8000-000000000005'
     OR v_pending <> 0 THEN
    RAISE EXCEPTION 'FAIL: rejection and pending-balance rollback were not atomic';
  END IF;

  -- Manager cannot approve their own request.
  INSERT INTO public.leave_requests
    (id, business_id, staff_id, leave_type_id, start_date, end_date, total_days, reason, status)
  VALUES
    ('e6200000-0000-7000-8000-000000000011',
     'e6200000-0000-7000-8000-000000000002',
     'e6200000-0000-7000-8000-000000000005',
     'e6200000-0000-7000-8000-000000000007',
     CURRENT_DATE + 30, CURRENT_DATE + 30, 1, 'self approval regression', 'pending');
  BEGIN
    PERFORM public.approve_leave_request(
      'e6200000-0000-7000-8000-000000000011',
      'e6200000-0000-7000-8000-000000000005',
      NULL
    );
  EXCEPTION WHEN SQLSTATE '42501' THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: manager approved their own leave request';
  END IF;
  RESET ROLE;
END
$behavior$;

ROLLBACK;
