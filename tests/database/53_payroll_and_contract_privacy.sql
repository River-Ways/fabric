-- Regression: payroll and sensitive HR records are private to the employee
-- and authorized management, not all members of the same business.
\set ON_ERROR_STOP on

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

INSERT INTO public.organizations (id, name)
VALUES ('c5300000-0000-4000-8000-000000000001', 'Payroll Privacy Test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id, slug)
VALUES ('c5300000-0000-4000-8000-000000000001', 'Payroll Privacy Test', 'c5300000-0000-4000-8000-000000000001', 'payroll-privacy-test'),
  ('c5300000-0000-4000-8000-000000000002', 'Other Payroll Business', 'c5300000-0000-4000-8000-000000000002', 'other-payroll-privacy-test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email) VALUES
  ('c5300000-0000-4000-8000-0000000000a1', 'payroll-owner@example.test'),
  ('c5300000-0000-4000-8000-0000000000a2', 'payroll-member-a@example.test'),
  ('c5300000-0000-4000-8000-0000000000a3', 'payroll-member-b@example.test'),
  ('c5300000-0000-4000-8000-0000000000a4', 'payroll-other-business@example.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, email, role, is_active)
VALUES
  ('c5300000-0000-4000-8000-000000000101', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-0000000000a1', 'Payroll Owner', 'payroll-owner@example.test', 'owner', true),
  ('c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-0000000000a2', 'Payroll Member A', 'payroll-member-a@example.test', 'staff', true),
  ('c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-0000000000a3', 'Payroll Member B', 'payroll-member-b@example.test', 'staff', true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_records (id, business_id, staff_id, pay_period, gross_pay, deductions, net_pay)
VALUES
  ('c5300000-0000-4000-8000-000000000201', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000102', '2026-10', 5000, 500, 4500),
  ('c5300000-0000-4000-8000-000000000202', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000103', '2026-10', 9000, 900, 8100)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_runs (id, business_id, period_start, period_end)
VALUES ('c5300000-0000-4000-8000-000000000401', 'c5300000-0000-4000-8000-000000000001', date '2026-10-01', date '2026-10-31')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.payroll_items (id, payroll_run_id, staff_id, basic_salary, net_salary, account_number)
VALUES
  ('c5300000-0000-4000-8000-000000000501', 'c5300000-0000-4000-8000-000000000401', 'c5300000-0000-4000-8000-000000000102', 5000, 4500, '0001112223'),
  ('c5300000-0000-4000-8000-000000000502', 'c5300000-0000-4000-8000-000000000401', 'c5300000-0000-4000-8000-000000000103', 9000, 8100, '0009998887')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.avenize_payroll_runs (id, business_id, period_start, period_end)
VALUES ('c5300000-0000-4000-8000-000000000411', 'c5300000-0000-4000-8000-000000000001', date '2026-10-01', date '2026-10-31')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.avenize_payroll_lines (id, payroll_run_id, business_id, employee_id, gross_pay, net_pay)
VALUES
  ('c5300000-0000-4000-8000-000000000511', 'c5300000-0000-4000-8000-000000000411', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000102', 5000, 4500),
  ('c5300000-0000-4000-8000-000000000512', 'c5300000-0000-4000-8000-000000000411', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000103', 9000, 8100)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.leave_types (id, business_id, name, code, days_per_year)
VALUES ('c5300000-0000-4000-8000-000000000421', 'c5300000-0000-4000-8000-000000000001', 'Annual Leave', 'ANNUAL', 21)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.leave_balances (id, staff_id, leave_type_id, year, total_days, used_days, pending_days)
VALUES
  ('c5300000-0000-4000-8000-000000000521', 'c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000421', 2026, 21, 2, 3),
  ('c5300000-0000-4000-8000-000000000522', 'c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-000000000421', 2026, 21, 3, 3),
  ('c5300000-0000-4000-8000-000000000523', 'c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000421', 2025, 21, 1, 1)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.leave_requests (id, staff_id, leave_type_id, start_date, end_date, days_requested, reason, business_id)
VALUES
  ('c5300000-0000-4000-8000-000000000601', 'c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000421', date '2026-11-10', date '2026-11-12', 3, 'Member A leave', 'c5300000-0000-4000-8000-000000000001'),
  ('c5300000-0000-4000-8000-000000000602', 'c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-000000000421', date '2026-11-17', date '2026-11-19', 3, 'Member B leave', 'c5300000-0000-4000-8000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.attendance_records (id, staff_id, business_id, date, status)
VALUES
  ('c5300000-0000-4000-8000-000000000701', 'c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000001', date '2026-10-01', 'present'),
  ('c5300000-0000-4000-8000-000000000702', 'c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-000000000001', date '2026-10-01', 'present')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.performance_reviews (id, staff_id, review_period, rating_overall, strengths)
VALUES
  ('c5300000-0000-4000-8000-000000000801', 'c5300000-0000-4000-8000-000000000102', '2026-Q3', 4, 'Member A strengths'),
  ('c5300000-0000-4000-8000-000000000802', 'c5300000-0000-4000-8000-000000000103', '2026-Q3', 3, 'Member B strengths')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.company_documents (id, business_id, title, document_type, file_url)
VALUES
  ('c5300000-0000-4000-8000-000000000901', 'c5300000-0000-4000-8000-000000000001', 'Staff Handbook', 'policy', 'business/handbook.pdf'),
  ('c5300000-0000-4000-8000-000000000902', 'c5300000-0000-4000-8000-000000000001', 'Company Strategy', 'strategy', 'business/strategy.pdf')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.legal_contracts (id, business_id, title, contract_type, counterparty, counterparty_type, owner_id)
VALUES
  ('c5300000-0000-4000-8000-000000000911', 'c5300000-0000-4000-8000-000000000001', 'Vendor Agreement', 'vendor', 'Vendor A', 'vendor', 'c5300000-0000-4000-8000-000000000101'),
  ('c5300000-0000-4000-8000-000000000912', 'c5300000-0000-4000-8000-000000000001', 'Employment Agreement', 'employment', 'Member B', 'employee', 'c5300000-0000-4000-8000-000000000101')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.receipt_documents (id, business_id, uploaded_by, storage_path, original_filename, status)
VALUES
  ('c5300000-0000-4000-8000-000000000921', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000001/c5300000-0000-4000-8000-000000000921.jpg', 'member-a.jpg', 'uploaded'),
  ('c5300000-0000-4000-8000-000000000922', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-000000000001/c5300000-0000-4000-8000-000000000922.jpg', 'member-b.jpg', 'uploaded')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_commissions (id, staff_id, deal_value, commission_amount, status)
VALUES
  ('c5300000-0000-4000-8000-000000000931', 'c5300000-0000-4000-8000-000000000102', 50000, 2500, 'pending'),
  ('c5300000-0000-4000-8000-000000000932', 'c5300000-0000-4000-8000-000000000103', 80000, 4000, 'pending')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_assignments (id, business_id, staff_id, assignment_type, entity_type, entity_id)
VALUES
  ('c5300000-0000-4000-8000-000000000941', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000102', 'general', 'project', 'c5300000-0000-4000-8000-000000000801'),
  ('c5300000-0000-4000-8000-000000000942', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000103', 'general', 'project', 'c5300000-0000-4000-8000-000000000802')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_offboarding_cases (id, business_id, staff_id, initiated_by, reason, effective_at, status)
VALUES
  ('c5300000-0000-4000-8000-000000000951', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000101', 'Test case A', now(), 'completed'),
  ('c5300000-0000-4000-8000-000000000952', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000103', 'c5300000-0000-4000-8000-000000000101', 'Test case B', now(), 'completed')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_offboarding_items (id, case_id, business_id, staff_id, table_name, column_name, records_count, action)
VALUES
  ('c5300000-0000-4000-8000-000000000961', 'c5300000-0000-4000-8000-000000000951', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000102', 'tasks', 'assignee_id', 1, 'preserved'),
  ('c5300000-0000-4000-8000-000000000962', 'c5300000-0000-4000-8000-000000000952', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000103', 'tasks', 'assignee_id', 1, 'preserved')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_secondary_roles (id, staff_id, role, label)
VALUES
  ('c5300000-0000-4000-8000-000000000971', 'c5300000-0000-4000-8000-000000000102', 'team_lead', 'Test secondary role A'),
  ('c5300000-0000-4000-8000-000000000972', 'c5300000-0000-4000-8000-000000000103', 'manager', 'Test secondary role B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_contracts (id, staff_id, start_date, salary_amount)
VALUES
  ('c5300000-0000-4000-8000-000000000301', 'c5300000-0000-4000-8000-000000000102', date '2026-01-01', 5000),
  ('c5300000-0000-4000-8000-000000000302', 'c5300000-0000-4000-8000-000000000103', date '2026-01-01', 9000)
ON CONFLICT (id) DO NOTHING;

-- Ordinary employee: own payroll and contract only.
SELECT set_config('request.jwt.claims', '{"sub":"c5300000-0000-4000-8000-0000000000a2","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

DO $member$
DECLARE v_count integer; v_updated integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.payroll_records;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see % payroll rows; expected own row only', v_count;
  END IF;

  UPDATE public.payroll_records
     SET net_pay = 1
   WHERE id = 'c5300000-0000-4000-8000-000000000202';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff updated another employee payroll record';
  END IF;

  SELECT count(*) INTO v_count FROM public.payroll_items;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see % legacy payroll items; expected own item only', v_count;
  END IF;
  UPDATE public.payroll_items SET net_salary = 1
   WHERE id = 'c5300000-0000-4000-8000-000000000502';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff updated another employee payroll item';
  END IF;

  SELECT count(*) INTO v_count FROM public.payroll_runs;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see management payroll-run totals';
  END IF;

  SELECT count(*) INTO v_count FROM public.avenize_payroll_runs;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see Avenize payroll-run totals';
  END IF;

  SELECT count(*) INTO v_count FROM public.avenize_payroll_lines;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see % Avenize payroll lines; expected own line only', v_count;
  END IF;
  UPDATE public.avenize_payroll_lines SET net_pay = 1
   WHERE id = 'c5300000-0000-4000-8000-000000000512';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff updated another employee Avenize payroll line';
  END IF;

  SELECT count(*) INTO v_count FROM public.leave_balances;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see % leave balances; expected own balance only', v_count;
  END IF;

  SELECT count(*) INTO v_count FROM public.leave_requests;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see % leave requests; expected own request only', v_count;
  END IF;
  UPDATE public.leave_requests SET status = 'approved'
   WHERE id = 'c5300000-0000-4000-8000-000000000601';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff approved their own leave request';
  END IF;

  BEGIN
    INSERT INTO public.leave_requests (staff_id, leave_type_id, start_date, end_date, days_requested, status, business_id)
    VALUES ('c5300000-0000-4000-8000-000000000102', 'c5300000-0000-4000-8000-000000000421', date '2026-12-01', date '2026-12-01', 1, 'approved', 'c5300000-0000-4000-8000-000000000001');
    RAISE EXCEPTION 'FAIL: employee inserted a pre-approved leave request';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;

  BEGIN
    PERFORM public.approve_leave_request(
      'c5300000-0000-4000-8000-000000000602',
      'c5300000-0000-4000-8000-000000000102',
      'unauthorized'
    );
    RAISE EXCEPTION 'FAIL: ordinary employee approved another leave request';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;

  SELECT count(*) INTO v_count FROM public.attendance_records;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see % attendance records; expected own record only', v_count;
  END IF;

  UPDATE public.attendance_records SET check_out = time '17:00'
   WHERE id = 'c5300000-0000-4000-8000-000000000701';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN
    RAISE EXCEPTION 'FAIL: employee can write attendance rows directly';
  END IF;

  BEGIN
    INSERT INTO public.attendance_records (staff_id, date, check_in, status)
    VALUES ('c5300000-0000-4000-8000-000000000102', date '2026-11-02', time '09:00', 'present');
    RAISE EXCEPTION 'FAIL: employee inserted attendance directly';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;

  PERFORM public.clock_in_staff(
    p_device := 'privacy-regression',
    p_network_state := 'online',
    p_client_event_id := 'c5300000-0000-4000-8000-000000000901'
  );
  PERFORM public.clock_out_staff(
    p_device := 'privacy-regression',
    p_network_state := 'online',
    p_client_event_id := 'c5300000-0000-4000-8000-000000000902'
  );

  SELECT count(*) INTO v_count FROM public.attendance_records
   WHERE staff_id = 'c5300000-0000-4000-8000-000000000102';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'FAIL: server-validated clock RPC did not record the employee session';
  END IF;

  SELECT count(*) INTO v_count FROM public.performance_reviews;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see % performance reviews; expected own review only', v_count;
  END IF;

  SELECT count(*) INTO v_count FROM public.staff_contracts;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: ordinary staff can see % contracts; expected own contract only', v_count;
  END IF;

  SELECT count(*) INTO v_count FROM public.company_documents;
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'FAIL: shared company documents should remain readable';
  END IF;
  INSERT INTO public.company_documents (id, business_id, title, document_type, file_url)
  VALUES ('c5300000-0000-4000-8000-000000000903', 'c5300000-0000-4000-8000-000000000001', 'Member Upload', 'policy', 'business/member-upload.pdf');
  UPDATE public.company_documents SET status = 'archived'
   WHERE id = 'c5300000-0000-4000-8000-000000000902';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN RAISE EXCEPTION 'FAIL: ordinary staff updated a shared company document'; END IF;
  DELETE FROM public.company_documents WHERE id = 'c5300000-0000-4000-8000-000000000902';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN RAISE EXCEPTION 'FAIL: ordinary staff deleted a shared company document'; END IF;

  SELECT count(*) INTO v_count FROM public.legal_contracts;
  IF v_count <> 0 THEN RAISE EXCEPTION 'FAIL: ordinary staff can read legal contracts'; END IF;

  SELECT count(*) INTO v_count FROM public.receipt_documents;
  IF v_count <> 1 THEN RAISE EXCEPTION 'FAIL: ordinary staff can read another employee receipt'; END IF;

  BEGIN
    PERFORM public.finalize_receipt_extraction(
      'c5300000-0000-4000-8000-000000000922',
      'unauthorized receipt text',
      '{"total":"9999","vendor":"Unauthorized"}'::jsonb
    );
    RAISE EXCEPTION 'FAIL: employee finalized another employee receipt';
  EXCEPTION WHEN SQLSTATE 'P0002' THEN
    NULL;
  END;

  BEGIN
    PERFORM public.confirm_receipt('c5300000-0000-4000-8000-000000000921');
    RAISE EXCEPTION 'FAIL: employee confirmed a receipt into cashflow';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM public.reject_receipt('c5300000-0000-4000-8000-000000000922');
    RAISE EXCEPTION 'FAIL: employee rejected another employee receipt';
  EXCEPTION WHEN SQLSTATE 'P0002' THEN
    NULL;
  END;

  PERFORM public.finalize_receipt_extraction(
    'c5300000-0000-4000-8000-000000000921',
    'member A receipt',
    '{"total":"1250","vendor":"Member A Shop","category":"operations"}'::jsonb
  );
  PERFORM public.reject_receipt('c5300000-0000-4000-8000-000000000921');

  SELECT count(*) INTO v_count FROM public.staff_commissions;
  IF v_count <> 1 THEN RAISE EXCEPTION 'FAIL: ordinary staff can read colleagues commissions'; END IF;
  UPDATE public.staff_commissions SET commission_amount = 1
   WHERE id = 'c5300000-0000-4000-8000-000000000931';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN RAISE EXCEPTION 'FAIL: employee changed their own commission'; END IF;

  SELECT count(*) INTO v_count FROM public.staff_assignments;
  IF v_count <> 1 THEN RAISE EXCEPTION 'FAIL: ordinary staff can read colleagues assignments'; END IF;
  UPDATE public.staff_assignments SET is_active = false
   WHERE id = 'c5300000-0000-4000-8000-000000000942';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 0 THEN RAISE EXCEPTION 'FAIL: employee changed a colleague assignment'; END IF;

  SELECT count(*) INTO v_count FROM public.staff_offboarding_cases;
  IF v_count <> 0 THEN RAISE EXCEPTION 'FAIL: ordinary staff can read offboarding cases'; END IF;
  SELECT count(*) INTO v_count FROM public.staff_offboarding_items;
  IF v_count <> 0 THEN RAISE EXCEPTION 'FAIL: ordinary staff can read offboarding items'; END IF;

  SELECT count(*) INTO v_count FROM public.staff_secondary_roles;
  IF v_count <> 1 THEN RAISE EXCEPTION 'FAIL: ordinary staff can read another employee secondary role'; END IF;
  BEGIN
    INSERT INTO public.staff_secondary_roles (staff_id, role, label)
    VALUES ('c5300000-0000-4000-8000-000000000102', 'manager', 'Self-granted manager');
    RAISE EXCEPTION 'FAIL: employee self-granted a secondary manager role';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END
$member$;

RESET ROLE;
RESET "request.jwt.claims";

-- Owner: business-wide payroll and contracts remain available.
SELECT set_config('request.jwt.claims', '{"sub":"c5300000-0000-4000-8000-0000000000a1","role":"authenticated"}', true);
SET LOCAL ROLE authenticated;

DO $owner$
DECLARE v_payroll integer; v_contracts integer; v_receipt_entry uuid; v_receipt_entry_again uuid;
BEGIN
  SELECT count(*) INTO v_payroll FROM public.payroll_records;
  SELECT count(*) INTO v_contracts FROM public.staff_contracts;
  IF v_payroll <> 2 OR v_contracts <> 2 THEN
    RAISE EXCEPTION 'FAIL: owner visibility incomplete (payroll %, contracts %)', v_payroll, v_contracts;
  END IF;

  SELECT count(*) INTO v_payroll FROM public.payroll_items;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both payroll items'; END IF;

  -- A business manager must not attach another tenant's employee to its payroll.
  BEGIN
    INSERT INTO public.payroll_items (id, payroll_run_id, staff_id, basic_salary, net_salary, account_number)
    VALUES ('c5300000-0000-4000-8000-000000000513', 'c5300000-0000-4000-8000-000000000401', 'c5300000-0000-4000-8000-000000000104', 7000, 6500, '0000000004');
    RAISE EXCEPTION 'FAIL: payroll item accepted a staff member from another business';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    UPDATE public.payroll_items
       SET staff_id = 'c5300000-0000-4000-8000-000000000104'
     WHERE id = 'c5300000-0000-4000-8000-000000000501';
    RAISE EXCEPTION 'FAIL: payroll item reassigned to another business';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    INSERT INTO public.avenize_payroll_lines (id, payroll_run_id, business_id, employee_id, gross_pay, net_pay)
    VALUES ('c5300000-0000-4000-8000-000000000514', 'c5300000-0000-4000-8000-000000000411', 'c5300000-0000-4000-8000-000000000001', 'c5300000-0000-4000-8000-000000000104', 7000, 6500);
    RAISE EXCEPTION 'FAIL: payroll line accepted an employee from another business';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    UPDATE public.avenize_payroll_lines
       SET employee_id = 'c5300000-0000-4000-8000-000000000104'
     WHERE id = 'c5300000-0000-4000-8000-000000000511';
    RAISE EXCEPTION 'FAIL: payroll line reassigned to another business';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  SELECT count(*) INTO v_payroll FROM public.payroll_runs;
  IF v_payroll <> 1 THEN RAISE EXCEPTION 'FAIL: owner cannot see payroll run totals'; END IF;
  SELECT count(*) INTO v_payroll FROM public.avenize_payroll_runs;
  IF v_payroll <> 1 THEN RAISE EXCEPTION 'FAIL: owner cannot see Avenize payroll run'; END IF;
  SELECT count(*) INTO v_payroll FROM public.avenize_payroll_lines;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both Avenize payroll lines'; END IF;
  SELECT count(*) INTO v_payroll FROM public.leave_balances;
  IF v_payroll <> 3 THEN RAISE EXCEPTION 'FAIL: owner cannot see all leave balances'; END IF;
  SELECT count(*) INTO v_payroll FROM public.leave_requests;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both leave requests'; END IF;

  UPDATE public.leave_requests SET status = 'approved'
   WHERE id = 'c5300000-0000-4000-8000-000000000601';
  GET DIAGNOSTICS v_payroll = ROW_COUNT;
  IF v_payroll <> 0 THEN RAISE EXCEPTION 'FAIL: manager can bypass leave approval RPC'; END IF;

  PERFORM public.approve_leave_request(
    'c5300000-0000-4000-8000-000000000601',
    'c5300000-0000-4000-8000-000000000101',
    'approved in regression'
  );
  PERFORM public.reject_leave_request(
    'c5300000-0000-4000-8000-000000000602',
    'c5300000-0000-4000-8000-000000000101',
    'rejected in regression'
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.leave_requests
    WHERE id = 'c5300000-0000-4000-8000-000000000601'
      AND status = 'approved'
      AND approved_by = 'c5300000-0000-4000-8000-000000000101'
      AND approved_at IS NOT NULL
  ) OR NOT EXISTS (
    SELECT 1 FROM public.leave_requests
    WHERE id = 'c5300000-0000-4000-8000-000000000602'
      AND status = 'rejected'
      AND rejection_reason = 'rejected in regression'
      AND approved_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'FAIL: guarded leave approval/rejection did not persist audit state';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.leave_balances
    WHERE staff_id = 'c5300000-0000-4000-8000-000000000102'
      AND year = 2026
      AND used_days = 5
      AND pending_days = 0
      AND updated_at IS NOT NULL
  ) OR NOT EXISTS (
    SELECT 1 FROM public.leave_balances
    WHERE staff_id = 'c5300000-0000-4000-8000-000000000103'
      AND year = 2026
      AND used_days = 3
      AND pending_days = 0
      AND updated_at IS NOT NULL
  ) OR NOT EXISTS (
    SELECT 1 FROM public.leave_balances
    WHERE staff_id = 'c5300000-0000-4000-8000-000000000102'
      AND year = 2025
      AND used_days = 1
      AND pending_days = 1
  ) THEN
    RAISE EXCEPTION 'FAIL: leave balance ledger was updated in the wrong year or not exactly once';
  END IF;

  SELECT count(*) INTO v_payroll FROM public.attendance_records;
  IF v_payroll <> 3 THEN RAISE EXCEPTION 'FAIL: owner cannot see all attendance records'; END IF;
  SELECT count(*) INTO v_payroll FROM public.performance_reviews;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both performance reviews'; END IF;

  SELECT count(*) INTO v_payroll FROM public.company_documents;
  IF v_payroll <> 3 THEN RAISE EXCEPTION 'FAIL: owner cannot see all shared company documents'; END IF;
  SELECT count(*) INTO v_payroll FROM public.legal_contracts;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both legal contracts'; END IF;
  SELECT count(*) INTO v_payroll FROM public.receipt_documents;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both receipts'; END IF;

  PERFORM public.finalize_receipt_extraction(
    'c5300000-0000-4000-8000-000000000922',
    'member B receipt',
    '{"total":"2750","vendor":"Member B Shop","category":"operations"}'::jsonb
  );
  v_receipt_entry := public.confirm_receipt('c5300000-0000-4000-8000-000000000922');
  v_receipt_entry_again := public.confirm_receipt('c5300000-0000-4000-8000-000000000922');
  IF v_receipt_entry IS DISTINCT FROM v_receipt_entry_again THEN
    RAISE EXCEPTION 'FAIL: receipt confirmation is not idempotent';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.receipt_documents
    WHERE id = 'c5300000-0000-4000-8000-000000000921' AND status = 'rejected'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.receipt_documents
    WHERE id = 'c5300000-0000-4000-8000-000000000922'
      AND status = 'confirmed'
      AND linked_transaction_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'FAIL: receipt ownership and management confirmation controls did not persist';
  END IF;

  SELECT count(*) INTO v_payroll FROM public.staff_commissions;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both staff commissions'; END IF;
  SELECT count(*) INTO v_payroll FROM public.staff_assignments;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both staff assignments'; END IF;
  SELECT count(*) INTO v_payroll FROM public.staff_offboarding_cases;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both offboarding cases'; END IF;
  SELECT count(*) INTO v_payroll FROM public.staff_offboarding_items;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both offboarding items'; END IF;
  SELECT count(*) INTO v_payroll FROM public.staff_secondary_roles;
  IF v_payroll <> 2 THEN RAISE EXCEPTION 'FAIL: owner cannot see both secondary role records'; END IF;

  RAISE NOTICE 'PASS: payroll and sensitive HR records are scoped correctly';
END
$owner$;

RESET ROLE;
RESET "request.jwt.claims";

ROLLBACK;
