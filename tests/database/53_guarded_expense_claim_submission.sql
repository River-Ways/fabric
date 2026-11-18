-- Expense claim submission validates tenant, category, amount, currency and receipt policy.
BEGIN;
INSERT INTO auth.users (id,email) VALUES
 ('e5300000-0000-0000-0000-000000000001','expense-member@integrity.test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.organizations (id,name) VALUES
 ('e5301000-0000-0000-0000-000000000001','Expense Submission Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id,name,organization_id) VALUES
 ('e5302000-0000-0000-0000-000000000001','Expense Submission Business','e5301000-0000-0000-0000-000000000001'),
 ('e5302000-0000-0000-0000-000000000002','Other Expense Business','e5301000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.staff (id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active) VALUES
 ('e5300000-0000-0000-0000-000000000001','e5302000-0000-0000-0000-000000000001','e5300000-0000-0000-0000-000000000001','Expense Member','Expense Member','expense-member@integrity.test','staff','staff',TRUE,TRUE)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.expense_categories (id,business_id,name,code,requires_receipt,max_amount,is_active) VALUES
 ('e5303000-0000-0000-0000-000000000001','e5302000-0000-0000-0000-000000000001','Meals','MEALS',FALSE,5000,TRUE),
 ('e5303000-0000-0000-0000-000000000002','e5302000-0000-0000-0000-000000000001','Travel','TRAVEL',TRUE,10000,TRUE),
 ('e5303000-0000-0000-0000-000000000003','e5302000-0000-0000-0000-000000000002','Other Business','OTHER',FALSE,NULL,TRUE)
ON CONFLICT (id) DO NOTHING;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',json_build_object('sub','e5300000-0000-0000-0000-000000000001','role','authenticated')::TEXT,FALSE);
SELECT * FROM public.submit_expense_claim(
 'e5302000-0000-0000-0000-000000000001',
 'e5303000-0000-0000-0000-000000000001',
 125.50,'ngn','Client lunch','2026-11-10','{}'
);
DO $valid$
BEGIN
 IF (SELECT count(*) FROM public.expense_claims WHERE business_id='e5302000-0000-0000-0000-000000000001' AND amount=125.50 AND status='pending') <> 1
 THEN RAISE EXCEPTION 'TEST FAIL: valid expense claim was not submitted'; END IF;
 RAISE NOTICE 'PASS: valid expense claim submitted';
END
$valid$;
DO $receipt$
BEGIN
 PERFORM public.submit_expense_claim(
  'e5302000-0000-0000-0000-000000000001',
  'e5303000-0000-0000-0000-000000000002',
  200,'NGN','Taxi receipt required','2026-11-10','{}'
 );
 RAISE EXCEPTION 'TEST FAIL: required-receipt category accepted no receipt';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%requires at least one receipt link%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: missing required receipt rejected';
END
$receipt$;
DO $cross_business$
BEGIN
 PERFORM public.submit_expense_claim(
  'e5302000-0000-0000-0000-000000000001',
  'e5303000-0000-0000-0000-000000000003',
  200,'NGN','Cross-business category','2026-11-10','{}'
 );
 RAISE EXCEPTION 'TEST FAIL: cross-business category accepted';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%Choose an active expense category%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: cross-business category rejected';
END
$cross_business$;
DO $invalid$
BEGIN
 PERFORM public.submit_expense_claim(
  'e5302000-0000-0000-0000-000000000001',
  'e5303000-0000-0000-0000-000000000001',
  -1,'NGN','Invalid amount','2026-11-10','{}'
 );
 RAISE EXCEPTION 'TEST FAIL: negative amount accepted';
EXCEPTION WHEN raise_exception THEN
 IF SQLERRM NOT LIKE '%greater than zero%' THEN RAISE; END IF;
 RAISE NOTICE 'PASS: invalid amount rejected';
END
$invalid$;
RESET ROLE;
ROLLBACK;
