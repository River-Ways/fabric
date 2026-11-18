-- Reimbursement reconciliation records evidence and transitions approved claims atomically.
BEGIN;
INSERT INTO auth.users (id,email) VALUES
 ('e5500000-0000-0000-0000-000000000001','reimbursement-manager@integrity.test'),
 ('e5500000-0000-0000-0000-000000000002','reimbursement-staff@integrity.test'),
 ('e5500000-0000-0000-0000-000000000003','reimbursement-observer@integrity.test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.organizations (id,name) VALUES
 ('e5501000-0000-0000-0000-000000000001','Reimbursement Integrity Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id,name,organization_id) VALUES
 ('e5502000-0000-0000-0000-000000000001','Reimbursement Integrity Business','e5501000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.staff (id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active) VALUES
 ('e5500000-0000-0000-0000-000000000001','e5502000-0000-0000-0000-000000000001','e5500000-0000-0000-0000-000000000001','Manager','Manager','reimbursement-manager@integrity.test','manager','staff',TRUE,TRUE),
 ('e5500000-0000-0000-0000-000000000002','e5502000-0000-0000-0000-000000000001','e5500000-0000-0000-0000-000000000002','Staff','Staff','reimbursement-staff@integrity.test','staff','staff',TRUE,TRUE),
 ('e5500000-0000-0000-0000-000000000003','e5502000-0000-0000-0000-000000000001','e5500000-0000-0000-0000-000000000003','Observer','Observer','reimbursement-observer@integrity.test','staff','staff',TRUE,TRUE)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.expense_claims (id,business_id,staff_id,amount,currency,description,expense_date,status,receipt_urls) VALUES
 ('e5503000-0000-0000-0000-000000000001','e5502000-0000-0000-0000-000000000001','e5500000-0000-0000-0000-000000000002',1250.50,'NGN','Client travel','2026-11-10','approved','{}'),
 ('e5503000-0000-0000-0000-000000000002','e5502000-0000-0000-0000-000000000001','e5500000-0000-0000-0000-000000000002',900,'NGN','Team supplies','2026-11-10','pending','{}'),
 ('e5503000-0000-0000-0000-000000000003','e5502000-0000-0000-0000-000000000001','e5500000-0000-0000-0000-000000000002',1250.50,'NGN','Client mileage','2026-11-10','approved','{}'),
 ('e5503000-0000-0000-0000-000000000004','e5502000-0000-0000-0000-000000000001','e5500000-0000-0000-0000-000000000001',400,'NGN','Manager own claim','2026-11-10','approved','{}')
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5500000-0000-0000-0000-000000000001','role','authenticated')::TEXT,FALSE);
DO $amount_mismatch$
BEGIN
 PERFORM public.record_expense_reimbursement('e5503000-0000-0000-0000-000000000001','BANK-REF-1001',1200,'NGN','2026-11-11','https://evidence.example.test/transfer.pdf',NULL);
 RAISE EXCEPTION 'TEST FAIL: mismatched paid amount accepted';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%exactly match%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: amount mismatch rejected';
END
$amount_mismatch$;
DO $pending$
BEGIN
 PERFORM public.record_expense_reimbursement('e5503000-0000-0000-0000-000000000002','BANK-REF-1002',900,'NGN','2026-11-11','https://evidence.example.test/transfer.pdf',NULL);
 RAISE EXCEPTION 'TEST FAIL: pending claim reimbursed';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%Only approved claims%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: pending claim cannot be reimbursed';
END
$pending$;
DO $self_reimbursement$
BEGIN
 PERFORM public.record_expense_reimbursement('e5503000-0000-0000-0000-000000000004','BANK-REF-SELF',400,'NGN','2026-11-11','https://evidence.example.test/self.pdf',NULL);
 RAISE EXCEPTION 'TEST FAIL: manager reconciled their own claim';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%cannot reconcile your own%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: finance approver cannot reconcile their own claim';
END
$self_reimbursement$;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5500000-0000-0000-0000-000000000002','role','authenticated')::TEXT,FALSE);
DO $role_guard$
BEGIN
 PERFORM public.record_expense_reimbursement('e5503000-0000-0000-0000-000000000003','BANK-REF-STAFF',1250.50,'NGN','2026-11-11','https://evidence.example.test/transfer.pdf',NULL);
 RAISE EXCEPTION 'TEST FAIL: staff member reconciled reimbursement';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%Only an owner, admin, or manager%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: non-manager cannot reconcile reimbursement';
END
$role_guard$;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5500000-0000-0000-0000-000000000001','role','authenticated')::TEXT,FALSE);
DO $success$
DECLARE v_result RECORD;
BEGIN
 SELECT * INTO v_result FROM public.record_expense_reimbursement(
  'e5503000-0000-0000-0000-000000000001','BANK-REF-1001',1250.50,'NGN','2026-11-11',
  'https://evidence.example.test/transfer.pdf','Matched to bank statement'
 );
 IF v_result.status <> 'reimbursed' THEN RAISE EXCEPTION 'TEST FAIL: reimbursement status not returned'; END IF;
 IF (SELECT status FROM public.expense_claims WHERE id='e5503000-0000-0000-0000-000000000001') <> 'reimbursed' THEN
  RAISE EXCEPTION 'TEST FAIL: claim status not updated';
 END IF;
 IF (SELECT count(*) FROM public.expense_reimbursements WHERE claim_id='e5503000-0000-0000-0000-000000000001') <> 1 THEN
  RAISE EXCEPTION 'TEST FAIL: reimbursement evidence not recorded';
 END IF;
 RAISE NOTICE 'PASS: approved claim reimbursed with one reconciliation record';
END
$success$;
DO $duplicate$
BEGIN
 PERFORM public.record_expense_reimbursement('e5503000-0000-0000-0000-000000000003','BANK-REF-1001',1250.50,'NGN','2026-11-11','https://evidence.example.test/transfer.pdf',NULL);
 RAISE EXCEPTION 'TEST FAIL: duplicate payment reference accepted';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%already been recorded%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: duplicate payment reference rejected';
END
$duplicate$;
-- The claimant and finance approver may read the reconciliation evidence.
DO $finance_read$
BEGIN
 IF NOT EXISTS (
   SELECT 1 FROM public.expense_reimbursements
   WHERE claim_id='e5503000-0000-0000-0000-000000000001'
 ) THEN
   RAISE EXCEPTION 'TEST FAIL: finance approver cannot read reimbursement evidence';
 END IF;
 RAISE NOTICE 'PASS: finance approver can read reimbursement evidence';
END
$finance_read$;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5500000-0000-0000-0000-000000000002','role','authenticated')::TEXT,FALSE);
DO $claimant_read$
BEGIN
 IF NOT EXISTS (
   SELECT 1 FROM public.expense_reimbursements
   WHERE claim_id='e5503000-0000-0000-0000-000000000001'
 ) THEN
   RAISE EXCEPTION 'TEST FAIL: claimant cannot read their reimbursement evidence';
 END IF;
 RAISE NOTICE 'PASS: claimant can read their reimbursement evidence';
END
$claimant_read$;
-- A different employee in the same business must not see another employee's
-- bank reference or evidence URL through the reimbursement ledger.
SELECT set_config('request.jwt.claims',json_build_object('sub','e5500000-0000-0000-0000-000000000003','role','authenticated')::TEXT,FALSE);
DO $privacy$
BEGIN
 IF EXISTS (
   SELECT 1 FROM public.expense_reimbursements
   WHERE claim_id='e5503000-0000-0000-0000-000000000001'
 ) THEN
   RAISE EXCEPTION 'TEST FAIL: unrelated employee can read reimbursement evidence';
 END IF;
 RAISE NOTICE 'PASS: unrelated employee cannot read reimbursement evidence';
END
$privacy$;
RESET ROLE;
ROLLBACK;
