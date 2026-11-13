-- P1 regression: tenant-scoped leave workflow and bank-account/GL linkage.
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
  VALUES ('e5300000-0000-7000-8000-000000000001', 'P1 Leave and Bank Probe')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES ('e5300000-0000-7000-8000-000000000002',
          'P1 Leave and Bank Probe', 'e5300000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email)
  VALUES
    ('e5300000-0000-7000-8000-000000000003', 'p1-owner@probe.test'),
    ('e5300000-0000-7000-8000-000000000005', 'p1-employee@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (
    id, business_id, user_id, name, full_name, email, role,
    member_kind, active, is_active
  ) VALUES
    ('e5300000-0000-7000-8000-000000000004',
     'e5300000-0000-7000-8000-000000000002',
     'e5300000-0000-7000-8000-000000000003',
     'P1 Owner', 'P1 Owner', 'p1-owner@probe.test', 'owner', 'staff', true, true),
    ('e5300000-0000-7000-8000-000000000006',
     'e5300000-0000-7000-8000-000000000002',
     'e5300000-0000-7000-8000-000000000005',
     'P1 Employee', 'P1 Employee', 'p1-employee@probe.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.oid
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
END;
$fixture$;

DO $test$
DECLARE
  v_type public.leave_types%ROWTYPE;
  v_request public.leave_requests%ROWTYPE;
  v_balance public.leave_balances%ROWTYPE;
  v_bank JSONB;
  v_account_id UUID;
  v_attendance_id UUID;
  v_check_in_at TIMESTAMPTZ;
  v_attendance_date DATE;
  v_count INTEGER;
BEGIN
  IF NOT has_function_privilege('authenticated', 'public.create_leave_request(uuid,uuid,date,date,numeric,boolean,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated cannot submit a leave request';
  END IF;
  IF has_function_privilege('anon', 'public.create_bank_account(uuid,text,text,text,text,numeric,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous can create bank accounts';
  END IF;

  -- Business owner configures a leave type.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5300000-0000-7000-8000-000000000003', 'role', 'authenticated')::text,
    true
  );
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);

  v_type := public.create_leave_type(
    'e5300000-0000-7000-8000-000000000002',
    'Annual Leave', 10, true
  );
  IF v_type.id IS NULL OR v_type.business_id <> 'e5300000-0000-7000-8000-000000000002' THEN
    RAISE EXCEPTION 'TEST FAIL: owner could not create a tenant-scoped leave type';
  END IF;

  -- Employee submits a valid request; business ID and both day-count columns
  -- are written by the server and the pending balance is reserved atomically.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5300000-0000-7000-8000-000000000005', 'role', 'authenticated')::text,
    true
  );
  v_request := public.create_leave_request(
    'e5300000-0000-7000-8000-000000000002',
    v_type.id, DATE '2026-12-01', DATE '2026-12-02', 2, false, NULL, 'Annual leave'
  );
  IF v_request.id IS NULL
     OR v_request.business_id <> 'e5300000-0000-7000-8000-000000000002'
     OR v_request.total_days <> 2
     OR v_request.days_requested <> 2
     OR v_request.staff_id <> 'e5300000-0000-7000-8000-000000000006' THEN
    RAISE EXCEPTION 'TEST FAIL: leave request data contract is incomplete';
  END IF;

  SELECT * INTO STRICT v_balance
  FROM public.leave_balances
  WHERE staff_id = v_request.staff_id
    AND leave_type_id = v_type.id
    AND year = 2026;
  IF v_balance.pending_days <> 2 OR v_balance.used_days <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: pending leave days were not reserved atomically';
  END IF;

  -- Overlapping requests are rejected rather than double-reserving entitlement.
  BEGIN
    PERFORM public.create_leave_request(
      'e5300000-0000-7000-8000-000000000002',
      v_type.id, DATE '2026-12-02', DATE '2026-12-03', 2, false, NULL, 'Overlap probe'
    );
    RAISE EXCEPTION 'TEST FAIL: overlapping leave request was accepted';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;

  -- Owner approves using the canonical RPC; the target employee's balance is
  -- updated in the same transaction, not the approver's balance.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5300000-0000-7000-8000-000000000003', 'role', 'authenticated')::text,
    true
  );
  v_request := public.approve_leave_request(
    v_request.id, 'e5300000-0000-7000-8000-000000000004', NULL
  );
  IF v_request.status <> 'approved' THEN
    RAISE EXCEPTION 'TEST FAIL: leave request was not approved';
  END IF;

  SELECT * INTO STRICT v_balance
  FROM public.leave_balances
  WHERE staff_id = 'e5300000-0000-7000-8000-000000000006'
    AND leave_type_id = v_type.id
    AND year = 2026;
  IF v_balance.used_days <> 2 OR v_balance.pending_days <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: approval did not transfer pending days to used days';
  END IF;

  -- A second request is rejected and its pending reservation is released.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5300000-0000-7000-8000-000000000005', 'role', 'authenticated')::text,
    true
  );
  v_request := public.create_leave_request(
    'e5300000-0000-7000-8000-000000000002',
    v_type.id, DATE '2026-12-10', DATE '2026-12-11', 2, false, NULL, 'Second request'
  );
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5300000-0000-7000-8000-000000000003', 'role', 'authenticated')::text,
    true
  );
  v_request := public.reject_leave_request(
    v_request.id, 'e5300000-0000-7000-8000-000000000004', 'Operational coverage'
  );
  IF v_request.status <> 'rejected' THEN
    RAISE EXCEPTION 'TEST FAIL: leave request was not rejected';
  END IF;

  SELECT * INTO STRICT v_balance
  FROM public.leave_balances
  WHERE staff_id = 'e5300000-0000-7000-8000-000000000006'
    AND leave_type_id = v_type.id
    AND year = 2026;
  IF v_balance.used_days <> 2 OR v_balance.pending_days <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: rejection did not release pending leave days';
  END IF;

  -- A regular staff member cannot approve a request through direct RPC access.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5300000-0000-7000-8000-000000000005', 'role', 'authenticated')::text,
    true
  );
  v_request := public.create_leave_request(
    'e5300000-0000-7000-8000-000000000002',
    v_type.id, DATE '2026-12-20', DATE '2026-12-20', 1, false, NULL, 'Third request'
  );
  BEGIN
    PERFORM public.approve_leave_request(
      v_request.id, 'e5300000-0000-7000-8000-000000000006', NULL
    );
    RAISE EXCEPTION 'TEST FAIL: ordinary staff approved a leave request';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  -- With no attendance policy row, the legacy bridge must still use the
  -- documented Africa/Lagos fallback rather than overwriting it with NULL.
  INSERT INTO public.attendance_records (
    business_id, staff_id, date, check_in, status
  ) VALUES (
    'e5300000-0000-7000-8000-000000000002',
    'e5300000-0000-7000-8000-000000000006',
    CURRENT_DATE, TIME '09:00', 'present'
  ) RETURNING id INTO v_attendance_id;

  SELECT check_in_at, date INTO v_check_in_at, v_attendance_date
  FROM public.attendance_records WHERE id = v_attendance_id;
  IF v_check_in_at IS NULL
     OR v_attendance_date IS DISTINCT FROM (v_check_in_at AT TIME ZONE 'Africa/Lagos')::date THEN
    RAISE EXCEPTION 'TEST FAIL: legacy attendance bridge did not apply the Lagos fallback';
  END IF;

  -- Owner creates a bank account; the RPC creates and links its GL asset account
  -- and stores only the final four account digits.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5300000-0000-7000-8000-000000000003', 'role', 'authenticated')::text,
    true
  );
  v_bank := public.create_bank_account(
    'e5300000-0000-7000-8000-000000000002',
    'Probe Bank', 'Operating Account', '1234567890', 'current', 1000, 'NGN'
  );
  IF COALESCE((v_bank->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: bank account creation failed: %', v_bank;
  END IF;
  v_account_id := (v_bank->>'account_id')::uuid;

  SELECT COUNT(*) INTO v_count
  FROM public.bank_accounts ba
  JOIN public.accounts a ON a.id = ba.account_id
  WHERE ba.id = (v_bank->>'bank_account_id')::uuid
    AND ba.business_id = 'e5300000-0000-7000-8000-000000000002'
    AND ba.account_number = '7890'
    AND ba.account_name = 'Operating Account'
    AND a.id = v_account_id
    AND a.type = 'asset'
    AND a.is_cash = true;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: bank account is not linked to a GL asset account or number was not masked';
  END IF;

  -- A regular employee cannot create bank accounts.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5300000-0000-7000-8000-000000000005', 'role', 'authenticated')::text,
    true
  );
  v_bank := public.create_bank_account(
    'e5300000-0000-7000-8000-000000000002',
    'Probe Bank', 'Unauthorized Account', '1234567890', 'current', 0, 'NGN'
  );
  IF COALESCE((v_bank->>'error') = 'NOT_AUTHORIZED', false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff created a bank account';
  END IF;

  RAISE NOTICE 'PASS: tenant-scoped leave create/approve/reject and bank-account GL linkage';
END;
$test$;

ROLLBACK;
