-- Payroll approval requires employee-line arithmetic and run-total reconciliation.
BEGIN;
INSERT INTO auth.users (id,email) VALUES
 ('e5200000-0000-0000-0000-000000000001','payroll-owner@integrity.test'),
 ('e5200000-0000-0000-0000-000000000002','payroll-staff@integrity.test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.organizations (id,name) VALUES
 ('e5201000-0000-0000-0000-000000000001','Payroll Integrity Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id,name,organization_id) VALUES
 ('e5202000-0000-0000-0000-000000000001','Payroll Integrity Business','e5201000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.staff (id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active) VALUES
 ('e5200000-0000-0000-0000-000000000001','e5202000-0000-0000-0000-000000000001','e5200000-0000-0000-0000-000000000001','Payroll Owner','Payroll Owner','payroll-owner@integrity.test','owner','owner',TRUE,TRUE),
 ('e5200000-0000-0000-0000-000000000002','e5202000-0000-0000-0000-000000000001','e5200000-0000-0000-0000-000000000002','Payroll Staff','Payroll Staff','payroll-staff@integrity.test','staff','staff',TRUE,TRUE)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payroll_runs (id,business_id,period_start,period_end,status,total_gross,total_deductions,total_net) VALUES
 ('e5203000-0000-0000-0000-000000000001','e5202000-0000-0000-0000-000000000001','2026-10-01','2026-10-31','calculated',1000,100,900),
 ('e5203000-0000-0000-0000-000000000002','e5202000-0000-0000-0000-000000000001','2026-09-01','2026-09-30','calculated',1000,100,900),
 ('e5203000-0000-0000-0000-000000000003','e5202000-0000-0000-0000-000000000001','2026-08-01','2026-08-31','draft',0,0,0)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.payroll_items (id,payroll_run_id,staff_id,basic_salary,allowances,overtime,bonuses,gross_salary,pension,paye,nhf,nsitf,other_deductions,total_deductions,net_salary) VALUES
 ('e5204000-0000-0000-0000-000000000001','e5203000-0000-0000-0000-000000000001','e5200000-0000-0000-0000-000000000002',1000,0,0,0,1000,50,30,10,10,0,100,900),
 ('e5204000-0000-0000-0000-000000000002','e5203000-0000-0000-0000-000000000002','e5200000-0000-0000-0000-000000000002',1000,0,0,0,1000,50,30,10,10,0,100,900)
ON CONFLICT (id) DO NOTHING;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5200000-0000-0000-0000-000000000001','role','authenticated')::TEXT,FALSE);
SELECT * FROM public.approve_payroll_run('e5203000-0000-0000-0000-000000000001');
DO $valid$
BEGIN
 IF (SELECT status FROM public.payroll_runs WHERE id='e5203000-0000-0000-0000-000000000001') <> 'approved'
 OR (SELECT count(*) FROM public.payroll_run_actions WHERE payroll_run_id='e5203000-0000-0000-0000-000000000001') <> 1
 THEN RAISE EXCEPTION 'TEST FAIL: reconciled payroll approval and audit did not commit'; END IF;
 RAISE NOTICE 'PASS: reconciled payroll approval is audited';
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
