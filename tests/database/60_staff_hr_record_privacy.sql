-- Employee contracts, documents and benefits are read-only to clients.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('60000000-0000-0000-0000-000000000001', 'Staff HR Privacy Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id)
VALUES
 ('60000000-0000-0000-0000-000000000101', 'Staff HR Business A', '60000000-0000-0000-0000-000000000001'),
 ('60000000-0000-0000-0000-000000000102', 'Staff HR Business B', '60000000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email)
VALUES
 ('60000000-0000-0000-0000-000000000201', 'staffhr-owner@test.invalid'),
 ('60000000-0000-0000-0000-000000000202', 'staffhr-manager@test.invalid'),
 ('60000000-0000-0000-0000-000000000203', 'staffhr-employee@test.invalid'),
 ('60000000-0000-0000-0000-000000000204', 'staffhr-peer@test.invalid'),
 ('60000000-0000-0000-0000-000000000205', 'staffhr-outsider@test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, active, is_active)
VALUES
 ('60000000-0000-0000-0000-000000000301', '60000000-0000-0000-0000-000000000101', '60000000-0000-0000-0000-000000000201', 'staffhr-owner@test.invalid', 'Staff HR Owner', 'Staff HR Owner', 'owner', 'owner', TRUE, TRUE),
 ('60000000-0000-0000-0000-000000000302', '60000000-0000-0000-0000-000000000101', '60000000-0000-0000-0000-000000000202', 'staffhr-manager@test.invalid', 'Staff HR Manager', 'Staff HR Manager', 'manager', 'staff', TRUE, TRUE),
 ('60000000-0000-0000-0000-000000000303', '60000000-0000-0000-0000-000000000101', '60000000-0000-0000-0000-000000000203', 'staffhr-employee@test.invalid', 'Staff HR Employee', 'Staff HR Employee', 'staff', 'staff', TRUE, TRUE),
 ('60000000-0000-0000-0000-000000000304', '60000000-0000-0000-0000-000000000101', '60000000-0000-0000-0000-000000000204', 'staffhr-peer@test.invalid', 'Staff HR Peer', 'Staff HR Peer', 'staff', 'staff', TRUE, TRUE),
 ('60000000-0000-0000-0000-000000000305', '60000000-0000-0000-0000-000000000102', '60000000-0000-0000-0000-000000000205', 'staffhr-outsider@test.invalid', 'Staff HR Outsider', 'Staff HR Outsider', 'staff', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_contracts (
 id, staff_id, contract_type, start_date, end_date, salary_amount, salary_frequency,
 probation_months, notice_period_days, status
) VALUES
 ('60000000-0000-0000-0000-000000000401','60000000-0000-0000-0000-000000000303','permanent',CURRENT_DATE - 365,NULL,250000,'monthly',3,30,'active'),
 ('60000000-0000-0000-0000-000000000402','60000000-0000-0000-0000-000000000304','contract',CURRENT_DATE - 180,NULL,180000,'monthly',1,14,'active'),
 ('60000000-0000-0000-0000-000000000403','60000000-0000-0000-0000-000000000305','permanent',CURRENT_DATE - 365,NULL,200000,'monthly',3,30,'active')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_documents (
 id, staff_id, document_type, title, file_url, expiry_date, notes
) VALUES
 ('60000000-0000-0000-0000-000000000501','60000000-0000-0000-0000-000000000303','id','Employee ID','https://private.test/employee-id',CURRENT_DATE + 365,'Employee document'),
 ('60000000-0000-0000-0000-000000000502','60000000-0000-0000-0000-000000000304','certificate','Peer Certificate','https://private.test/peer-certificate',NULL,'Peer document'),
 ('60000000-0000-0000-0000-000000000503','60000000-0000-0000-0000-000000000305','id','Foreign ID','https://private.test/foreign-id',CURRENT_DATE + 365,'Foreign document')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff_benefits (
 id, staff_id, benefit_type, description, amount, frequency, is_active
) VALUES
 ('60000000-0000-0000-0000-000000000601','60000000-0000-0000-0000-000000000303','health','Employee health cover',15000,'monthly',TRUE),
 ('60000000-0000-0000-0000-000000000602','60000000-0000-0000-0000-000000000304','transport','Peer transport',10000,'monthly',TRUE),
 ('60000000-0000-0000-0000-000000000603','60000000-0000-0000-0000-000000000305','health','Foreign health cover',12000,'monthly',TRUE)
ON CONFLICT (id) DO NOTHING;

SELECT set_config('request.jwt.claims', json_build_object('sub','60000000-0000-0000-0000-000000000203','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $employee_hr_privacy$
BEGIN
  IF (SELECT count(*) FROM public.staff_contracts) <> 1
     OR (SELECT count(*) FROM public.staff_documents) <> 1
     OR (SELECT count(*) FROM public.staff_benefits) <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: employee can see a colleague HR record';
  END IF;
  BEGIN
    UPDATE public.staff_contracts SET salary_amount = 1
    WHERE id='60000000-0000-0000-0000-000000000401';
    RAISE EXCEPTION 'TEST FAIL: employee edited own contract terms';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: employee cannot alter own contract';
  END;
  BEGIN
    UPDATE public.staff_documents SET file_url = 'https://fake.invalid/verified'
    WHERE id='60000000-0000-0000-0000-000000000501';
    RAISE EXCEPTION 'TEST FAIL: employee altered own document metadata';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: employee cannot alter document metadata or verification link';
  END;
  BEGIN
    UPDATE public.staff_benefits SET amount = 999999
    WHERE id='60000000-0000-0000-0000-000000000601';
    RAISE EXCEPTION 'TEST FAIL: employee altered own benefit amount';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: employee cannot alter benefit amounts';
  END;
END
$employee_hr_privacy$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','60000000-0000-0000-0000-000000000202','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $manager_hr_visibility$
BEGIN
  IF (SELECT count(*) FROM public.staff_contracts) <> 2
     OR (SELECT count(*) FROM public.staff_documents) <> 2
     OR (SELECT count(*) FROM public.staff_benefits) <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: manager cannot view business HR records';
  END IF;
  BEGIN
    UPDATE public.staff_contracts SET salary_amount = 1
    WHERE id='60000000-0000-0000-0000-000000000401';
    RAISE EXCEPTION 'TEST FAIL: manager changed contract outside a guarded workflow';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: manager direct contract edits denied';
  END;
END
$manager_hr_visibility$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','60000000-0000-0000-0000-000000000205','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $foreign_hr_isolation$
BEGIN
  IF (SELECT count(*) FROM public.staff_contracts) <> 1
     OR (SELECT count(*) FROM public.staff_documents) <> 1
     OR (SELECT count(*) FROM public.staff_benefits) <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: cross-business HR record visibility detected';
  END IF;
  RAISE NOTICE 'PASS: employees see only their own business HR records';
END
$foreign_hr_isolation$;
RESET ROLE;

ROLLBACK;
