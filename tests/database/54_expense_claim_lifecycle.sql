-- Pending expense claims support audited receipt attachment and claimant cancellation.
BEGIN;
INSERT INTO auth.users (id,email) VALUES
 ('e5400000-0000-0000-0000-000000000001','expense-lifecycle@integrity.test'),
 ('e5400000-0000-0000-0000-000000000002','expense-manager@integrity.test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.organizations (id,name) VALUES
 ('e5401000-0000-0000-0000-000000000001','Expense Lifecycle Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id,name,organization_id) VALUES
 ('e5402000-0000-0000-0000-000000000001','Expense Lifecycle Business','e5401000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.staff (id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active) VALUES
 ('e5400000-0000-0000-0000-000000000001','e5402000-0000-0000-0000-000000000001','e5400000-0000-0000-0000-000000000001','Claimant','Claimant','expense-lifecycle@integrity.test','staff','staff',TRUE,TRUE),
 ('e5400000-0000-0000-0000-000000000002','e5402000-0000-0000-0000-000000000001','e5400000-0000-0000-0000-000000000002','Manager','Manager','expense-manager@integrity.test','manager','staff',TRUE,TRUE)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.expense_categories (id,business_id,name,code,requires_receipt,is_active) VALUES
 ('e5403000-0000-0000-0000-000000000001','e5402000-0000-0000-0000-000000000001','Travel','TRAVEL',TRUE,TRUE)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.expense_claims (id,business_id,staff_id,category_id,amount,currency,description,expense_date,status,receipt_urls) VALUES
 ('e5404000-0000-0000-0000-000000000001','e5402000-0000-0000-0000-000000000001','e5400000-0000-0000-0000-000000000001','e5403000-0000-0000-0000-000000000001',250,'NGN','Taxi to client site','2026-11-10','pending','{}'),
 ('e5404000-0000-0000-0000-000000000002','e5402000-0000-0000-0000-000000000001','e5400000-0000-0000-0000-000000000001','e5403000-0000-0000-0000-000000000001',300,'NGN','Airport transfer','2026-11-10','pending','{}')
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5400000-0000-0000-0000-000000000002','role','authenticated')::TEXT,FALSE);
DO $manager_cannot_attach$
BEGIN
 PERFORM public.attach_expense_claim_receipts('e5404000-0000-0000-0000-000000000001',ARRAY['https://receipts.example.test/manager.pdf']);
 RAISE EXCEPTION 'TEST FAIL: manager attached receipt on claimant behalf';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%Only the active claimant%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: manager cannot attach claimant receipt links';
END
$manager_cannot_attach$;
DO $approval_guard$
BEGIN
 PERFORM public.decide_expense_claim('e5404000-0000-0000-0000-000000000001','approve',NULL);
 RAISE EXCEPTION 'TEST FAIL: required-receipt claim approved without receipt';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%receipt link is required%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: approval blocked until receipt link is attached';
END
$approval_guard$;

SELECT set_config('request.jwt.claims',json_build_object('sub','e5400000-0000-0000-0000-000000000001','role','authenticated')::TEXT,FALSE);
SELECT * FROM public.attach_expense_claim_receipts(
 'e5404000-0000-0000-0000-000000000001',
 ARRAY['https://receipts.example.test/taxi.pdf']
);
DO $receipt$
BEGIN
 IF cardinality((SELECT receipt_urls FROM public.expense_claims WHERE id='e5404000-0000-0000-0000-000000000001')) <> 1 THEN
  RAISE EXCEPTION 'TEST FAIL: receipt link not attached';
 END IF;
 IF (SELECT count(*) FROM public.expense_claim_actions WHERE claim_id='e5404000-0000-0000-0000-000000000001' AND decision='receipt_added') <> 1 THEN
  RAISE EXCEPTION 'TEST FAIL: receipt attachment not audited';
 END IF;
 RAISE NOTICE 'PASS: receipt link attached and audited';
END
$receipt$;
DO $bad_url$
BEGIN
 PERFORM public.attach_expense_claim_receipts('e5404000-0000-0000-0000-000000000001',ARRAY['http://insecure.example.test/r']);
 RAISE EXCEPTION 'TEST FAIL: HTTP receipt link accepted';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%HTTPS URLs%' AND SQLERRM NOT LIKE '%valid-length HTTPS%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: non-HTTPS receipt link rejected';
END
$bad_url$;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5400000-0000-0000-0000-000000000002','role','authenticated')::TEXT,FALSE);
SELECT * FROM public.decide_expense_claim('e5404000-0000-0000-0000-000000000001','approve',NULL);
SELECT set_config('request.jwt.claims',json_build_object('sub','e5400000-0000-0000-0000-000000000001','role','authenticated')::TEXT,FALSE);
DO $approved_not_cancellable$
BEGIN
 PERFORM public.cancel_expense_claim('e5404000-0000-0000-0000-000000000001','Trying to undo approval');
 RAISE EXCEPTION 'TEST FAIL: approved claim was cancelled';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%Only pending expense claims%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: approved claim cannot be cancelled';
END
$approved_not_cancellable$;
SELECT * FROM public.cancel_expense_claim('e5404000-0000-0000-0000-000000000002','Duplicate submission');
DO $cancel$
BEGIN
 IF (SELECT status FROM public.expense_claims WHERE id='e5404000-0000-0000-0000-000000000002') <> 'cancelled' THEN
  RAISE EXCEPTION 'TEST FAIL: pending claim not cancelled';
 END IF;
 IF (SELECT count(*) FROM public.expense_claim_actions WHERE claim_id='e5404000-0000-0000-0000-000000000002' AND decision='cancelled' AND reason='Duplicate submission') <> 1 THEN
  RAISE EXCEPTION 'TEST FAIL: cancellation reason not audited';
 END IF;
 RAISE NOTICE 'PASS: claimant cancellation and reason audited';
END
$cancel$;
RESET ROLE;
ROLLBACK;
