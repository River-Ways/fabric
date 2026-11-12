-- Bank, tax, receivable and payable records are finance-only and RPC-written.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('63330000-0000-0000-0000-000000000001', 'Finance Privacy Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id)
VALUES
 ('63330000-0000-0000-0000-000000000101', 'Finance Business A', '63330000-0000-0000-0000-000000000001'),
 ('63330000-0000-0000-0000-000000000102', 'Finance Business B', '63330000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id, email)
VALUES
 ('63330000-0000-0000-0000-000000000201', 'finance-owner@test.invalid'),
 ('63330000-0000-0000-0000-000000000202', 'finance-manager@test.invalid'),
 ('63330000-0000-0000-0000-000000000203', 'finance-staff@test.invalid'),
 ('63330000-0000-0000-0000-000000000204', 'finance-foreign-manager@test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, active, is_active)
VALUES
 ('63330000-0000-0000-0000-000000000301', '63330000-0000-0000-0000-000000000101', '63330000-0000-0000-0000-000000000201', 'finance-owner@test.invalid', 'Finance Owner', 'Finance Owner', 'owner', 'owner', TRUE, TRUE),
 ('63330000-0000-0000-0000-000000000302', '63330000-0000-0000-0000-000000000101', '63330000-0000-0000-0000-000000000202', 'finance-manager@test.invalid', 'Finance Manager', 'Finance Manager', 'manager', 'staff', TRUE, TRUE),
 ('63330000-0000-0000-0000-000000000303', '63330000-0000-0000-0000-000000000101', '63330000-0000-0000-0000-000000000203', 'finance-staff@test.invalid', 'Finance Staff', 'Finance Staff', 'staff', 'staff', TRUE, TRUE),
 ('63330000-0000-0000-0000-000000000304', '63330000-0000-0000-0000-000000000102', '63330000-0000-0000-0000-000000000204', 'finance-foreign-manager@test.invalid', 'Foreign Finance Manager', 'Foreign Finance Manager', 'manager', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.accounts (id,business_id,code,name,type,is_active,is_cash,bank_account_id,opening_balance,opening_balance_date)
VALUES
 ('63330000-0000-0000-0000-000000000401','63330000-0000-0000-0000-000000000101','BANK-TEST-A','Finance Bank A','asset',TRUE,TRUE,'63330000-0000-0000-0000-000000000501',100000,CURRENT_DATE),
 ('63330000-0000-0000-0000-000000000402','63330000-0000-0000-0000-000000000102','BANK-TEST-B','Finance Bank B','asset',TRUE,TRUE,'63330000-0000-0000-0000-000000000502',200000,CURRENT_DATE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.bank_accounts (id,business_id,account_id,bank_name,account_name,account_number,account_type,currency,balance,is_active)
VALUES
 ('63330000-0000-0000-0000-000000000501','63330000-0000-0000-0000-000000000101','63330000-0000-0000-0000-000000000401','Bank A','Business Account A','1111222233','current','NGN',100000,TRUE),
 ('63330000-0000-0000-0000-000000000502','63330000-0000-0000-0000-000000000102','63330000-0000-0000-0000-000000000402','Bank B','Business Account B','9999888877','savings','NGN',200000,TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.bank_transactions (id,bank_account_id,transaction_date,description,reference,debit_amount,credit_amount,balance_after,is_reconciled)
VALUES
 ('63330000-0000-0000-0000-000000000601','63330000-0000-0000-0000-000000000501',CURRENT_DATE,'A transaction','FIN-A-1',0,5000,105000,FALSE),
 ('63330000-0000-0000-0000-000000000602','63330000-0000-0000-0000-000000000502',CURRENT_DATE,'B transaction','FIN-B-1',0,7000,207000,FALSE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.debtors (id,business_id,client_name,invoice_number,original_amount,outstanding_amount,status)
VALUES
 ('63330000-0000-0000-0000-000000000701','63330000-0000-0000-0000-000000000101','Client A','DEBT-A',100000,50000,'outstanding'),
 ('63330000-0000-0000-0000-000000000702','63330000-0000-0000-0000-000000000102','Client B','DEBT-B',200000,100000,'outstanding')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.creditors (id,business_id,supplier_name,invoice_number,original_amount,outstanding_amount,status)
VALUES
 ('63330000-0000-0000-0000-000000000711','63330000-0000-0000-0000-000000000101','Supplier A','CRED-A',80000,40000,'outstanding'),
 ('63330000-0000-0000-0000-000000000712','63330000-0000-0000-0000-000000000102','Supplier B','CRED-B',90000,45000,'outstanding')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.vat_records (id,business_id,record_type,invoice_number,invoice_date,client_name,base_amount,vat_amount,total_amount,status)
VALUES
 ('63330000-0000-0000-0000-000000000721','63330000-0000-0000-0000-000000000101','sales','VAT-A',CURRENT_DATE,'Client A',10000,750,10750,'pending'),
 ('63330000-0000-0000-0000-000000000722','63330000-0000-0000-0000-000000000102','sales','VAT-B',CURRENT_DATE,'Client B',20000,1500,21500,'pending')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.wht_records (id,business_id,record_type,beneficiary_name,service_type,gross_amount,withholding_rate,withholding_amount,status)
VALUES
 ('63330000-0000-0000-0000-000000000731','63330000-0000-0000-0000-000000000101','withheld','Supplier A','Consulting',10000,5,500,'pending'),
 ('63330000-0000-0000-0000-000000000732','63330000-0000-0000-0000-000000000102','withheld','Supplier B','Consulting',20000,5,1000,'pending')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.tax_configurations (id,business_id,tax_type,name,rate_percentage,is_active)
VALUES
 ('63330000-0000-0000-0000-000000000741','63330000-0000-0000-0000-000000000101','vat','Business A VAT',7.5,TRUE),
 ('63330000-0000-0000-0000-000000000742','63330000-0000-0000-0000-000000000102','vat','Business B VAT',7.5,TRUE)
ON CONFLICT (id) DO NOTHING;

SELECT set_config('request.jwt.claims', json_build_object('sub','63330000-0000-0000-0000-000000000203','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $finance_staff_denied$
BEGIN
  IF (SELECT count(*) FROM public.bank_accounts) <> 0
     OR (SELECT count(*) FROM public.bank_transactions) <> 0
     OR (SELECT count(*) FROM public.debtors) <> 0
     OR (SELECT count(*) FROM public.creditors) <> 0
     OR (SELECT count(*) FROM public.vat_records) <> 0
     OR (SELECT count(*) FROM public.wht_records) <> 0
     OR (SELECT count(*) FROM public.tax_configurations) <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff can read finance-sensitive records';
  END IF;
  BEGIN
    INSERT INTO public.debtors (business_id,client_name,original_amount,outstanding_amount)
    VALUES ('63330000-0000-0000-0000-000000000101','Unauthorized',100,100);
    RAISE EXCEPTION 'TEST FAIL: ordinary staff inserted debtor directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct financial table writes denied';
  END;
  BEGIN
    PERFORM public.create_vat_record('63330000-0000-0000-0000-000000000101','sales','UNAUTH',CURRENT_DATE,'Client',100,7.5);
    RAISE EXCEPTION 'TEST FAIL: ordinary staff invoked finance create RPC';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: finance create RPCs require finance role';
  END;
  BEGIN
    UPDATE public.tax_configurations SET rate_percentage=99
    WHERE id='63330000-0000-0000-0000-000000000741';
    RAISE EXCEPTION 'TEST FAIL: ordinary staff changed tax configuration';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: tax configuration mutation is finance-only';
  END;
END
$finance_staff_denied$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','63330000-0000-0000-0000-000000000204','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $finance_foreign_tenant$
BEGIN
  IF (SELECT count(*) FROM public.bank_accounts) <> 1
     OR (SELECT count(*) FROM public.bank_transactions) <> 1
     OR (SELECT count(*) FROM public.debtors) <> 1
     OR (SELECT count(*) FROM public.creditors) <> 1
     OR (SELECT count(*) FROM public.vat_records) <> 1
     OR (SELECT count(*) FROM public.wht_records) <> 1
     OR (SELECT count(*) FROM public.tax_configurations) <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: finance manager cross-business isolation failed';
  END IF;
  RAISE NOTICE 'PASS: finance manager sees only own business records';
END
$finance_foreign_tenant$;
RESET ROLE;

SELECT set_config('request.jwt.claims', json_build_object('sub','63330000-0000-0000-0000-000000000202','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $finance_manager_workflows$
DECLARE v_bank UUID; v_vat UUID; v_wht UUID; v_debtor UUID; v_creditor UUID; v_gl UUID;
BEGIN
  IF (SELECT count(*) FROM public.bank_accounts) <> 1
     OR (SELECT count(*) FROM public.bank_transactions) <> 1
     OR (SELECT count(*) FROM public.debtors) <> 1
     OR (SELECT count(*) FROM public.creditors) <> 1
     OR (SELECT count(*) FROM public.vat_records) <> 1
     OR (SELECT count(*) FROM public.wht_records) <> 1
     OR (SELECT count(*) FROM public.tax_configurations) <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: finance manager cannot see business A finance data';
  END IF;

  v_bank := public.create_bank_account(
    '63330000-0000-0000-0000-000000000101','New Business Account','Test Bank',
    '123456789012','current',250000
  );
  SELECT account_id INTO v_gl FROM public.bank_accounts WHERE id=v_bank;
  IF v_gl IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.accounts a
    WHERE a.id=v_gl AND a.business_id='63330000-0000-0000-0000-000000000101'
      AND a.type='asset' AND a.bank_account_id=v_bank::TEXT
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: bank account and chart-of-accounts entry not linked atomically';
  END IF;
  BEGIN
    PERFORM public.create_bank_account(
      '63330000-0000-0000-0000-000000000101','Duplicate Account','Other Bank',
      '1234-5678-9012','current',0
    );
    RAISE EXCEPTION 'TEST FAIL: duplicate normalized bank account accepted';
  EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE 'PASS: duplicate bank account number rejected';
  END;

  v_vat := public.create_vat_record(
    '63330000-0000-0000-0000-000000000101','sales','VAT-NEW',CURRENT_DATE,
    'New Client',100000,7500
  );
  IF NOT EXISTS (SELECT 1 FROM public.vat_records WHERE id=v_vat AND total_amount=107500 AND status='pending') THEN
    RAISE EXCEPTION 'TEST FAIL: VAT total not calculated server-side';
  END IF;
  BEGIN
    PERFORM public.create_vat_record(
      '63330000-0000-0000-0000-000000000101','sales','VAT-INVALID',CURRENT_DATE,
      'New Client',100000,-1
    );
    RAISE EXCEPTION 'TEST FAIL: negative VAT accepted';
  EXCEPTION WHEN invalid_parameter_value THEN
    RAISE NOTICE 'PASS: invalid VAT amount rejected';
  END;

  v_wht := public.create_wht_record(
    '63330000-0000-0000-0000-000000000101','withheld','New Supplier',
    'Consulting',200000,5
  );
  IF NOT EXISTS (SELECT 1 FROM public.wht_records WHERE id=v_wht AND withholding_amount=10000) THEN
    RAISE EXCEPTION 'TEST FAIL: WHT amount not calculated server-side';
  END IF;
  BEGIN
    PERFORM public.create_wht_record(
      '63330000-0000-0000-0000-000000000101','withheld','New Supplier',
      'Consulting',200000,150
    );
    RAISE EXCEPTION 'TEST FAIL: invalid WHT rate accepted';
  EXCEPTION WHEN invalid_parameter_value THEN
    RAISE NOTICE 'PASS: invalid WHT rate rejected';
  END;

  v_debtor := public.create_debtor_record(
    '63330000-0000-0000-0000-000000000101','New Client','client@example.test',
    '+15550000000','DEBT-NEW',100000,65000,CURRENT_DATE+30
  );
  IF NOT EXISTS (SELECT 1 FROM public.debtors WHERE id=v_debtor AND outstanding_amount=65000 AND status='outstanding') THEN
    RAISE EXCEPTION 'TEST FAIL: debtor record not created correctly';
  END IF;
  BEGIN
    PERFORM public.create_debtor_record(
      '63330000-0000-0000-0000-000000000101','New Client',NULL,NULL,
      'DEBT-INVALID',100000,120000,NULL
    );
    RAISE EXCEPTION 'TEST FAIL: debtor outstanding exceeds original amount';
  EXCEPTION WHEN invalid_parameter_value THEN
    RAISE NOTICE 'PASS: debtor amount reconciliation enforced';
  END;

  v_creditor := public.create_creditor_record(
    '63330000-0000-0000-0000-000000000101','New Supplier','supplier@example.test',
    'CRED-NEW',80000,40000,CURRENT_DATE+30
  );
  IF NOT EXISTS (SELECT 1 FROM public.creditors WHERE id=v_creditor AND outstanding_amount=40000 AND status='outstanding') THEN
    RAISE EXCEPTION 'TEST FAIL: creditor record not created correctly';
  END IF;
END
$finance_manager_workflows$;
RESET ROLE;

DO $finance_audit_private$
BEGIN
  IF (SELECT count(*) FROM public.finance_record_actions WHERE action='created') <> 5 THEN
    RAISE EXCEPTION 'TEST FAIL: finance record creation audit is incomplete';
  END IF;
  IF has_table_privilege('authenticated','public.finance_record_actions','SELECT') THEN
    RAISE EXCEPTION 'TEST FAIL: finance audit records are directly readable';
  END IF;
  RAISE NOTICE 'PASS: finance creation audit is retained privately';
END
$finance_audit_private$;

ROLLBACK;
