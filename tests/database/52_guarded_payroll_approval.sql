-- Payroll approval requires employee-line arithmetic and run-total reconciliation.
BEGIN;
INSERT INTO auth.users (id,email) VALUES
 ('e5200000-0000-0000-0000-000000000001','payroll-owner@integrity.test'),
 ('e5200000-0000-0000-0000-000000000002','payroll-staff@integrity.test'),
 ('e5200000-0000-0000-0000-000000000003','foreign-payroll-staff@integrity.test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.organizations (id,name) VALUES
 ('e5201000-0000-0000-0000-000000000001','Payroll Integrity Org'),
 ('e5201000-0000-0000-0000-000000000002','Foreign Payroll Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id,name,organization_id) VALUES
 ('e5202000-0000-0000-0000-000000000001','Payroll Integrity Business','e5201000-0000-0000-0000-000000000001'),
 ('e5202000-0000-0000-0000-000000000002','Foreign Payroll Business','e5201000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.staff (id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active) VALUES
 ('e5200000-0000-0000-0000-000000000001','e5202000-0000-0000-0000-000000000001','e5200000-0000-0000-0000-000000000001','Payroll Owner','Payroll Owner','payroll-owner@integrity.test','owner','owner',TRUE,TRUE),
 ('e5200000-0000-0000-0000-000000000002','e5202000-0000-0000-0000-000000000001','e5200000-0000-0000-0000-000000000002','Payroll Staff','Payroll Staff','payroll-staff@integrity.test','staff','staff',TRUE,TRUE),
 ('e5200000-0000-0000-0000-000000000003','e5202000-0000-0000-0000-000000000002','e5200000-0000-0000-0000-000000000003','Foreign Payroll Staff','Foreign Payroll Staff','foreign-payroll-staff@integrity.test','staff','staff',TRUE,TRUE)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payroll_runs (id,business_id,period_start,period_end,status,total_gross,total_deductions,total_net) VALUES
 ('e5203000-0000-0000-0000-000000000001','e5202000-0000-0000-0000-000000000001','2026-10-01','2026-10-31','calculated',1000,100,900),
 ('e5203000-0000-0000-0000-000000000002','e5202000-0000-0000-0000-000000000001','2026-09-01','2026-09-30','calculated',1000,100,900),
 ('e5203000-0000-0000-0000-000000000003','e5202000-0000-0000-0000-000000000001','2026-08-01','2026-08-31','draft',0,0,0),
 ('e5203000-0000-0000-0000-000000000004','e5202000-0000-0000-0000-000000000001','2026-07-01','2026-07-31','calculated',NULL,NULL,NULL),
 ('e5203000-0000-0000-0000-000000000005','e5202000-0000-0000-0000-000000000001','2026-06-01','2026-06-30','calculated',1000,100,900),
 ('e5203000-0000-0000-0000-000000000006','e5202000-0000-0000-0000-000000000001','2026-05-01','2026-05-31','calculated',2000,200,1800),
 ('e5203000-0000-0000-0000-000000000007','e5202000-0000-0000-0000-000000000001','2026-04-01','2026-04-30','calculated',-100,0,-100),
 ('e5203000-0000-0000-0000-000000000008','e5202000-0000-0000-0000-000000000001','2026-03-01','2026-03-31','calculated',1000,100,900)
ON CONFLICT (id) DO NOTHING;
UPDATE public.payroll_runs SET created_by = 'e5200000-0000-0000-0000-000000000001' WHERE id = 'e5203000-0000-0000-0000-000000000008';
INSERT INTO public.payroll_items (id,payroll_run_id,staff_id,basic_salary,allowances,overtime,bonuses,gross_salary,pension,paye,nhf,nsitf,other_deductions,total_deductions,net_salary) VALUES
 ('e5204000-0000-0000-0000-000000000001','e5203000-0000-0000-0000-000000000001','e5200000-0000-0000-0000-000000000002',1000,0,0,0,1000,50,30,10,10,0,100,900),
 ('e5204000-0000-0000-0000-000000000002','e5203000-0000-0000-0000-000000000002','e5200000-0000-0000-0000-000000000002',1000,0,0,0,1000,50,30,10,10,0,100,900),
 ('e5204000-0000-0000-0000-000000000003','e5203000-0000-0000-0000-000000000004','e5200000-0000-0000-0000-000000000002',1000,0,0,0,1000,50,30,10,10,0,100,900),
 ('e5204000-0000-0000-0000-000000000004','e5203000-0000-0000-0000-000000000005','e5200000-0000-0000-0000-000000000003',1000,0,0,0,1000,50,30,10,10,0,100,900),
 ('e5204000-0000-0000-0000-000000000005','e5203000-0000-0000-0000-000000000006','e5200000-0000-0000-0000-000000000002',1000,0,0,0,1000,50,30,10,10,0,100,900),
 ('e5204000-0000-0000-0000-000000000006','e5203000-0000-0000-0000-000000000006','e5200000-0000-0000-0000-000000000002',1000,0,0,0,1000,50,30,10,10,0,100,900),
 ('e5204000-0000-0000-0000-000000000007','e5203000-0000-0000-0000-000000000007','e5200000-0000-0000-0000-000000000002',-100,0,0,0,-100,0,0,0,0,0,0,-100),
 ('e5204000-0000-0000-0000-000000000008','e5203000-0000-0000-0000-000000000008','e5200000-0000-0000-0000-000000000002',1000,0,0,0,1000,50,30,10,10,0,100,900)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payroll_records (
 id, business_id, staff_id, pay_period, gross_pay, deductions, net_pay, status, details
) VALUES
 ('e5205000-0000-0000-0000-000000000001','e5202000-0000-0000-0000-000000000001','e5200000-0000-0000-0000-000000000002','2026-10',1000,100,900,'approved','{"basic_salary":1000}'::jsonb),
 ('e5205000-0000-0000-0000-000000000002','e5202000-0000-0000-0000-000000000001','e5200000-0000-0000-0000-000000000002','2026-11',1000,100,900,'draft','{"basic_salary":1000}'::jsonb),
 ('e5205000-0000-0000-0000-000000000003','e5202000-0000-0000-0000-000000000001','e5200000-0000-0000-0000-000000000001','2026-10',2000,200,1800,'paid','{"basic_salary":2000}'::jsonb),
 ('e5205000-0000-0000-0000-000000000004','e5202000-0000-0000-0000-000000000002','e5200000-0000-0000-0000-000000000003','2026-10',500,50,450,'paid','{"basic_salary":500}'::jsonb)
ON CONFLICT (id) DO NOTHING;
DO $cross_business_payroll_record$
BEGIN
  INSERT INTO public.payroll_records (
    id, business_id, staff_id, pay_period, gross_pay, deductions, net_pay, status
  ) VALUES (
    'e5205000-0000-0000-0000-000000000005',
    'e5202000-0000-0000-0000-000000000001',
    'e5200000-0000-0000-0000-000000000003',
    '2026-12', 500, 50, 450, 'paid'
  );
  RAISE EXCEPTION 'TEST FAIL: payroll record accepted a staff member from another business';
EXCEPTION WHEN check_violation THEN
  RAISE NOTICE 'PASS: payroll record staff/business mismatch is rejected';
END
$cross_business_payroll_record$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5200000-0000-0000-0000-000000000001','role','authenticated')::TEXT,FALSE);
SELECT * FROM public.approve_payroll_run('e5203000-0000-0000-0000-000000000001');
DO $valid$
DECLARE v_runs INTEGER; v_items INTEGER; v_actions INTEGER; v_payslips INTEGER;
BEGIN
 IF (SELECT status FROM public.payroll_runs WHERE id='e5203000-0000-0000-0000-000000000001') <> 'approved'
 OR (SELECT count(*) FROM public.payroll_run_actions WHERE payroll_run_id='e5203000-0000-0000-0000-000000000001') <> 1
 THEN RAISE EXCEPTION 'TEST FAIL: reconciled payroll approval and audit did not commit'; END IF;
 SELECT count(*) INTO v_runs FROM public.payroll_runs WHERE id='e5203000-0000-0000-0000-000000000001';
 SELECT count(*) INTO v_items FROM public.payroll_items WHERE payroll_run_id='e5203000-0000-0000-0000-000000000001';
 SELECT count(*) INTO v_actions FROM public.payroll_run_actions WHERE payroll_run_id='e5203000-0000-0000-0000-000000000001';
 SELECT count(*) INTO v_payslips FROM public.payroll_records WHERE business_id='e5202000-0000-0000-0000-000000000001';
 IF v_runs <> 1 OR v_items <> 1 OR v_actions <> 1 OR v_payslips <> 3 THEN
   RAISE EXCEPTION 'TEST FAIL: finance approver cannot read its payroll run, lines, audit and payslip ledger (payslips %) ', v_payslips;
 END IF;
 RAISE NOTICE 'PASS: finance approver can read payroll run, lines and audit';
END
$valid$;
DO $empty$
BEGIN
 PERFORM public.approve_payroll_run('e5203000-0000-0000-0000-000000000002');
 RAISE EXCEPTION 'TEST FAIL: empty payroll run approved';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%no employee pay lines%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: empty payroll run rejected';
END
$empty$;
DO $null_totals$
BEGIN
  PERFORM public.approve_payroll_run('e5203000-0000-0000-0000-000000000004');
  RAISE EXCEPTION 'TEST FAIL: payroll run with NULL totals was approved';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%totals are missing or do not reconcile%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: NULL payroll totals are rejected';
END
$null_totals$;

DO $cross_business_line$
BEGIN
  PERFORM public.approve_payroll_run('e5203000-0000-0000-0000-000000000005');
  RAISE EXCEPTION 'TEST FAIL: cross-business payroll line was approved';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%another business%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: cross-business payroll lines are rejected';
END
$cross_business_line$;

DO $duplicate_line$
BEGIN
  PERFORM public.approve_payroll_run('e5203000-0000-0000-0000-000000000006');
  RAISE EXCEPTION 'TEST FAIL: duplicate employee payroll lines were approved';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%duplicate employee pay lines%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: duplicate employee payroll lines are rejected';
END
$duplicate_line$;

DO $negative_line$
BEGIN
  PERFORM public.approve_payroll_run('e5203000-0000-0000-0000-000000000007');
  RAISE EXCEPTION 'TEST FAIL: negative payroll values were approved';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%negative pay or deduction values%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: negative payroll values are rejected';
END
$negative_line$;

DO $self_approval$
BEGIN
  PERFORM public.approve_payroll_run('e5203000-0000-0000-0000-000000000008');
  RAISE EXCEPTION 'TEST FAIL: payroll creator approved their own run';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%different approver%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: payroll creator cannot approve their own run';
END
$self_approval$;

DO $write_guard$
BEGIN
  BEGIN
    DELETE FROM public.payroll_runs
    WHERE id = 'e5203000-0000-0000-0000-000000000003';
    RAISE EXCEPTION 'TEST FAIL: authenticated client deleted payroll run directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct payroll run deletion denied';
  END;

  BEGIN
    UPDATE public.payroll_items SET net_salary = 1
    WHERE id = 'e5204000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: authenticated client edited payroll pay lines directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct payroll pay-line edits denied';
  END;
END
$write_guard$;

SELECT * FROM public.delete_draft_payroll_run('e5203000-0000-0000-0000-000000000003');
DO $draft_deleted$
BEGIN
  IF EXISTS (SELECT 1 FROM public.payroll_runs WHERE id='e5203000-0000-0000-0000-000000000003') THEN
    RAISE EXCEPTION 'TEST FAIL: guarded draft payroll deletion did not remove the run';
  END IF;
  RAISE NOTICE 'PASS: authorized draft payroll deletion uses the guarded RPC';
END
$draft_deleted$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5200000-0000-0000-0000-000000000002','role','authenticated')::TEXT,FALSE);
DO $payroll_privacy$
DECLARE v_runs INTEGER; v_items INTEGER; v_actions INTEGER;
BEGIN
 SELECT count(*) INTO v_runs FROM public.payroll_runs WHERE business_id='e5202000-0000-0000-0000-000000000001';
 SELECT count(*) INTO v_items FROM public.payroll_items;
 SELECT count(*) INTO v_actions FROM public.payroll_run_actions;
 IF v_runs <> 0 OR v_items <> 0 OR v_actions <> 0 THEN
   RAISE EXCEPTION 'TEST FAIL: ordinary staff can read payroll data (runs %, lines %, actions %)', v_runs, v_items, v_actions;
 END IF;
 RAISE NOTICE 'PASS: ordinary staff cannot read payroll runs, salary lines or payroll audit';
END
$payroll_privacy$;

DO $payroll_records_own_privacy$
DECLARE v_own INTEGER; v_draft INTEGER; v_other INTEGER;
BEGIN
 SELECT count(*) INTO v_own FROM public.payroll_records
 WHERE id='e5205000-0000-0000-0000-000000000001';
 SELECT count(*) INTO v_draft FROM public.payroll_records
 WHERE id='e5205000-0000-0000-0000-000000000002';
 SELECT count(*) INTO v_other FROM public.payroll_records
 WHERE id='e5205000-0000-0000-0000-000000000003';
 IF v_own <> 1 OR v_draft <> 0 OR v_other <> 0 THEN
   RAISE EXCEPTION 'TEST FAIL: employee payslip visibility wrong (own %, draft %, colleague %)', v_own, v_draft, v_other;
 END IF;
 RAISE NOTICE 'PASS: employee sees only own approved/paid payslips, never drafts or colleague salary';

 BEGIN
   UPDATE public.payroll_records SET net_pay = 1
   WHERE id='e5205000-0000-0000-0000-000000000001';
   RAISE EXCEPTION 'TEST FAIL: employee edited a payslip directly';
 EXCEPTION WHEN insufficient_privilege THEN
   RAISE NOTICE 'PASS: direct payslip updates denied';
 END;
 BEGIN
   INSERT INTO public.payroll_records (business_id, staff_id, pay_period, gross_pay, deductions, net_pay, status)
   VALUES ('e5202000-0000-0000-0000-000000000001','e5200000-0000-0000-0000-000000000002','2026-12',1000,100,900,'draft');
   RAISE EXCEPTION 'TEST FAIL: employee inserted a payslip directly';
 EXCEPTION WHEN insufficient_privilege THEN
   RAISE NOTICE 'PASS: direct payslip inserts denied';
 END;
 BEGIN
   DELETE FROM public.payroll_records WHERE id='e5205000-0000-0000-0000-000000000001';
   RAISE EXCEPTION 'TEST FAIL: employee deleted a payslip directly';
 EXCEPTION WHEN insufficient_privilege THEN
   RAISE NOTICE 'PASS: direct payslip deletes denied';
 END;
END
$payroll_records_own_privacy$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5200000-0000-0000-0000-000000000003','role','authenticated')::TEXT,FALSE);
DO $foreign_payroll_record_privacy$
DECLARE v_own INTEGER; v_foreign_business INTEGER;
BEGIN
 SELECT count(*) INTO v_own FROM public.payroll_records
 WHERE id='e5205000-0000-0000-0000-000000000004';
 SELECT count(*) INTO v_foreign_business FROM public.payroll_records
 WHERE business_id='e5202000-0000-0000-0000-000000000001';
 IF v_own <> 1 OR v_foreign_business <> 0 THEN
   RAISE EXCEPTION 'TEST FAIL: foreign employee can read another business payslip';
 END IF;
 RAISE NOTICE 'PASS: employee can read own paid payslip but not another tenant payroll';
END
$foreign_payroll_record_privacy$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5200000-0000-0000-0000-000000000002','role','authenticated')::TEXT,FALSE);

DO $legacy_payroll_entries_privacy$
BEGIN
  PERFORM 1 FROM public.payroll_entries LIMIT 1;
  RAISE EXCEPTION 'TEST FAIL: ordinary staff can read the legacy payroll entries table';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: legacy payroll entries are not exposed to ordinary staff';
END
$legacy_payroll_entries_privacy$;

DO $payroll_write_guards$
BEGIN
  BEGIN
    UPDATE public.payroll_runs SET total_net = 1
    WHERE id = 'e5203000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: ordinary staff updated payroll totals directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct payroll run updates are denied';
  END;

  BEGIN
    INSERT INTO public.payroll_runs (business_id, period_start, period_end, status)
    VALUES ('e5202000-0000-0000-0000-000000000001', '2026-05-01', '2026-05-31', 'draft');
    RAISE EXCEPTION 'TEST FAIL: ordinary staff inserted payroll runs directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct payroll run inserts are denied';
  END;

  BEGIN
    DELETE FROM public.payroll_runs WHERE id = 'e5203000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: ordinary staff deleted payroll runs directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct payroll run deletes are denied';
  END;
END
$payroll_write_guards$;

DO $staff$
BEGIN
 PERFORM public.approve_payroll_run('e5203000-0000-0000-0000-000000000002');
 RAISE EXCEPTION 'TEST FAIL: ordinary staff approved payroll';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%Only an owner, admin, or manager%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: ordinary staff cannot approve payroll';
END
$staff$;
RESET ROLE;
ROLLBACK;
