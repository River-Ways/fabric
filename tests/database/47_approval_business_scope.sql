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

  INSERT INTO public.leave_types (id, business_id, code, name, days_per_year, is_paid, is_active)
  VALUES ('e7000000-0000-7000-8000-000000000011',
          'e7000000-0000-7000-8000-000000000003',
          'PROBE_ANNUAL_B', 'Annual Leave', 20, true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leave_balances (id, staff_id, leave_type_id, year, total_days, used_days, pending_days)
  VALUES ('e7000000-0000-7000-8000-000000000012',
          'e7000000-0000-7000-8000-000000000009',
          'e7000000-0000-7000-8000-000000000011',
          EXTRACT(YEAR FROM current_date)::integer, 20, 0, 3)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leave_requests (
    id, business_id, staff_id, leave_type_id, start_date, end_date,
    total_days, reason, status
  ) VALUES (
    'e7000000-0000-7000-8000-000000000013',
    'e7000000-0000-7000-8000-000000000003',
    'e7000000-0000-7000-8000-000000000009',
    'e7000000-0000-7000-8000-000000000011',
    (date_trunc('year', current_date)::date + 10), (date_trunc('year', current_date)::date + 11), 2, 'approval scope probe', 'pending'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.leave_requests (
    id, business_id, staff_id, leave_type_id, start_date, end_date,
    total_days, reason, status
  ) VALUES (
    'e7000000-0000-7000-8000-000000000015',
    'e7000000-0000-7000-8000-000000000003',
    'e7000000-0000-7000-8000-000000000009',
    'e7000000-0000-7000-8000-000000000011',
    (date_trunc('year', current_date)::date + 20), (date_trunc('year', current_date)::date + 20), 1, 'rejection scope probe', 'pending'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.expense_claims (
    id, business_id, staff_id, amount, description, expense_date, status
  ) VALUES
    ('e7000000-0000-7000-8000-000000000014',
     'e7000000-0000-7000-8000-000000000003',
     'e7000000-0000-7000-8000-000000000009',
     500, 'approval scope probe', current_date, 'pending'),
    ('e7000000-0000-7000-8000-000000000016',
     'e7000000-0000-7000-8000-000000000003',
     'e7000000-0000-7000-8000-000000000009',
     250, 'rejection scope probe', current_date, 'pending'),
    ('e7000000-0000-7000-8000-000000000017',
     'e7000000-0000-7000-8000-000000000003',
     'e7000000-0000-7000-8000-000000000009',
     100, 'direct update guard probe', current_date, 'pending')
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
  v_reject_expense text;
  v_reimburse_expense text;
BEGIN
  SELECT pg_get_functiondef('public.approve_leave_request(uuid,uuid,text)'::regprocedure) INTO v_leave;
  SELECT pg_get_functiondef('public.approve_expense_claim(uuid,uuid,text)'::regprocedure) INTO v_expense;
  SELECT pg_get_functiondef('public.reject_expense_claim(uuid,uuid,text)'::regprocedure) INTO v_reject_expense;
  SELECT pg_get_functiondef('public.mark_expense_claim_reimbursed(uuid,uuid)'::regprocedure) INTO v_reimburse_expense;

  IF position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_leave)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_leave)) = 0
     OR position('S.BUSINESS_ID = V_BUSINESS_ID' IN upper(v_expense)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_expense)) = 0
     OR position('S.BUSINESS_ID = V_BUSINESS_ID' IN upper(v_reject_expense)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_reject_expense)) = 0
     OR position('S.BUSINESS_ID = V_BUSINESS_ID' IN upper(v_reimburse_expense)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_reimburse_expense)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: approval/reimbursement actor resolution is not target-business scoped';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.approve_expense_claim(uuid,uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.reject_expense_claim(uuid,uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.mark_expense_claim_reimbursed(uuid,uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.approve_expense_claim(uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.reject_expense_claim(uuid,uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.mark_expense_claim_reimbursed(uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: expense lifecycle RPC grants are not restricted to authenticated callers';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
     WHERE tgrelid = 'public.expense_claims'::regclass
       AND tgname = 'expense_claims_guard_approval_transition'
       AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: expense status transition guard trigger is missing';
  END IF;
END
$contract$;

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
  v_rejected_status text;
  v_rejection_reason text;
  v_submitted_request public.leave_requests%ROWTYPE;
  v_actor_pending numeric;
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
     OR v_pending_days IS DISTINCT FROM 1 THEN
    RAISE EXCEPTION 'TEST FAIL: target-business leave approval or balance update did not persist';
  END IF;

  PERFORM public.reject_leave_request(
    'e7000000-0000-7000-8000-000000000015',
    'e7000000-0000-7000-8000-000000000008',
    'rejected in target business'
  );

  SELECT status, rejection_reason INTO v_rejected_status, v_rejection_reason
  FROM public.leave_requests
  WHERE id = 'e7000000-0000-7000-8000-000000000015';

  SELECT pending_days INTO v_pending_days
  FROM public.leave_balances
  WHERE id = 'e7000000-0000-7000-8000-000000000012';

  IF v_rejected_status IS DISTINCT FROM 'rejected'
     OR v_rejection_reason IS DISTINCT FROM 'rejected in target business'
     OR v_pending_days IS DISTINCT FROM 0 THEN
    RAISE EXCEPTION 'TEST FAIL: target-business leave rejection did not release pending balance';
  END IF;

  v_submitted_request := public.submit_leave_request(
    'e7000000-0000-7000-8000-000000000003',
    'e7000000-0000-7000-8000-000000000011',
    (date_trunc('year', current_date)::date + 5),
    (date_trunc('year', current_date)::date + 5),
    1,
    false,
    null,
    'submitted atomically in target business'
  );

  SELECT pending_days INTO v_actor_pending
  FROM public.leave_balances
  WHERE staff_id = 'e7000000-0000-7000-8000-000000000008'
    AND leave_type_id = 'e7000000-0000-7000-8000-000000000011'
    AND year = EXTRACT(YEAR FROM current_date)::integer;

  IF v_submitted_request.status IS DISTINCT FROM 'pending'
     OR v_submitted_request.business_id IS DISTINCT FROM 'e7000000-0000-7000-8000-000000000003'
     OR v_submitted_request.staff_id IS DISTINCT FROM 'e7000000-0000-7000-8000-000000000008'
     OR v_actor_pending IS DISTINCT FROM 1 THEN
    RAISE EXCEPTION 'TEST FAIL: leave submission did not atomically create request and pending balance';
  END IF;

  -- Duplicate/overlapping submissions must not reserve the same dates twice.
  BEGIN
    PERFORM public.submit_leave_request(
      'e7000000-0000-7000-8000-000000000003',
      'e7000000-0000-7000-8000-000000000011',
      (date_trunc('year', current_date)::date + 5),
      (date_trunc('year', current_date)::date + 5),
      1,
      false,
      null,
      'duplicate overlapping request'
    );
    RAISE EXCEPTION 'TEST FAIL: overlapping leave request unexpectedly succeeded';
  EXCEPTION
    WHEN SQLSTATE '23P01' THEN
      RAISE NOTICE 'PASS: overlapping leave request was rejected';
  END;

  SELECT pending_days INTO v_actor_pending
  FROM public.leave_balances
  WHERE staff_id = 'e7000000-0000-7000-8000-000000000008'
    AND leave_type_id = 'e7000000-0000-7000-8000-000000000011'
    AND year = EXTRACT(YEAR FROM current_date)::integer;

  IF v_actor_pending IS DISTINCT FROM 1 THEN
    RAISE EXCEPTION 'TEST FAIL: rejected overlapping request changed the pending balance';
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

  PERFORM public.reject_expense_claim(
    'e7000000-0000-7000-8000-000000000016',
    'e7000000-0000-7000-8000-000000000008',
    'receipt details are incomplete'
  );

  IF (SELECT status FROM public.expense_claims WHERE id = 'e7000000-0000-7000-8000-000000000016') IS DISTINCT FROM 'rejected'
     OR (SELECT approver_comments FROM public.expense_claims WHERE id = 'e7000000-0000-7000-8000-000000000016') IS DISTINCT FROM 'receipt details are incomplete' THEN
    RAISE EXCEPTION 'TEST FAIL: target-business expense rejection did not persist';
  END IF;

  PERFORM public.mark_expense_claim_reimbursed(
    'e7000000-0000-7000-8000-000000000014',
    'e7000000-0000-7000-8000-000000000008'
  );

  IF (SELECT status FROM public.expense_claims WHERE id = 'e7000000-0000-7000-8000-000000000014') IS DISTINCT FROM 'reimbursed'
     OR (SELECT reimbursed_by FROM public.expense_claims WHERE id = 'e7000000-0000-7000-8000-000000000014') IS DISTINCT FROM 'e7000000-0000-7000-8000-000000000008' THEN
    RAISE EXCEPTION 'TEST FAIL: target-business expense reimbursement did not persist';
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
    PERFORM public.reject_leave_request(
      'e7000000-0000-7000-8000-000000000015',
      'e7000000-0000-7000-8000-000000000010',
      'foreign rejection'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user unexpectedly rejected leave in business B';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: cross-business leave rejection is denied';
  END;

  BEGIN
    PERFORM public.submit_leave_request(
      'e7000000-0000-7000-8000-000000000003',
      'e7000000-0000-7000-8000-000000000011',
      (date_trunc('year', current_date)::date + 6),
      (date_trunc('year', current_date)::date + 6),
      1,
      false,
      null,
      'foreign submission'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user unexpectedly submitted leave in business B';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: cross-business leave submission is denied';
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

  BEGIN
    PERFORM public.reject_expense_claim(
      'e7000000-0000-7000-8000-000000000016',
      'e7000000-0000-7000-8000-000000000010',
      'foreign rejection'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user unexpectedly rejected expense in business B';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: cross-business expense rejection is denied';
  END;

  BEGIN
    PERFORM public.mark_expense_claim_reimbursed(
      'e7000000-0000-7000-8000-000000000014',
      'e7000000-0000-7000-8000-000000000010'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user unexpectedly reimbursed expense in business B';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: cross-business expense reimbursement is denied';
  END;

  -- Ordinary staff must not bypass the approval RPC through a direct table update.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e7000000-0000-7000-8000-000000000005', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    UPDATE public.expense_claims
       SET status = 'approved',
           approved_by = 'e7000000-0000-7000-8000-000000000009',
           approved_at = now()
     WHERE id = 'e7000000-0000-7000-8000-000000000017';
    RAISE EXCEPTION 'TEST FAIL: ordinary staff bypassed the guarded approval RPC';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: direct status update by ordinary staff is denied';
  END;

  IF (SELECT status FROM public.expense_claims WHERE id = 'e7000000-0000-7000-8000-000000000017') IS DISTINCT FROM 'pending' THEN
    RAISE EXCEPTION 'TEST FAIL: rejected direct status update changed the claim';
  END IF;
END
$negative$;

ROLLBACK;
