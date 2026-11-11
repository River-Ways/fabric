-- Chart-of-accounts and general-ledger data are finance-only and guarded.
BEGIN;

INSERT INTO public.organizations (id,name)
VALUES ('64440000-0000-0000-0000-000000000001','Accounting Privacy Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id,name,organization_id)
VALUES
 ('64440000-0000-0000-0000-000000000101','Accounting Business A','64440000-0000-0000-0000-000000000001'),
 ('64440000-0000-0000-0000-000000000102','Accounting Business B','64440000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO auth.users (id,email)
VALUES
 ('64440000-0000-0000-0000-000000000201','accounting-owner@test.invalid'),
 ('64440000-0000-0000-0000-000000000202','accounting-manager@test.invalid'),
 ('64440000-0000-0000-0000-000000000203','accounting-staff@test.invalid'),
 ('64440000-0000-0000-0000-000000000204','accounting-foreign-manager@test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id,business_id,user_id,email,name,full_name,role,member_kind,active,is_active)
VALUES
 ('64440000-0000-0000-0000-000000000301','64440000-0000-0000-0000-000000000101','64440000-0000-0000-0000-000000000201','accounting-owner@test.invalid','Accounting Owner','Accounting Owner','owner','owner',TRUE,TRUE),
 ('64440000-0000-0000-0000-000000000302','64440000-0000-0000-0000-000000000101','64440000-0000-0000-0000-000000000202','accounting-manager@test.invalid','Accounting Manager','Accounting Manager','manager','staff',TRUE,TRUE),
 ('64440000-0000-0000-0000-000000000303','64440000-0000-0000-0000-000000000101','64440000-0000-0000-0000-000000000203','accounting-staff@test.invalid','Accounting Staff','Accounting Staff','staff','staff',TRUE,TRUE),
 ('64440000-0000-0000-0000-000000000304','64440000-0000-0000-0000-000000000102','accounting-foreign-manager@test.invalid','accounting-foreign-manager@test.invalid','Foreign Accounting Manager','Foreign Accounting Manager','manager','staff',TRUE,TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.accounts (id,business_id,code,name,type,opening_balance,is_active,is_cash,currency)
VALUES
 ('64440000-0000-0000-0000-000000000401','64440000-0000-0000-0000-000000000101','1000','Cash','asset',0,TRUE,TRUE,'NGN'),
 ('64440000-0000-0000-0000-000000000402','64440000-0000-0000-0000-000000000101','5000','Operating Expense','expense',0,TRUE,FALSE,'NGN'),
 ('64440000-0000-0000-0000-000000000403','64440000-0000-0000-0000-000000000102','1000','Foreign Cash','asset',0,TRUE,TRUE,'NGN')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.journal_entries (
 id,business_id,entry_number,date,description,status,posted_by,posted_at,currency,created_at,updated_at
) VALUES
 ('64440000-0000-0000-0000-000000000501','64440000-0000-0000-0000-000000000101','JE-PRIV-A',CURRENT_DATE,'Business A opening test','posted','64440000-0000-0000-0000-000000000201',NOW(),'NGN',NOW(),NOW()),
 ('64440000-0000-0000-0000-000000000502','64440000-0000-0000-0000-000000000102','JE-PRIV-B',CURRENT_DATE,'Business B opening test','posted','64440000-0000-0000-0000-000000000204',NOW(),'NGN',NOW(),NOW())
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.journal_lines (
 business_id,journal_entry_id,account_id,debit,credit,description,currency,created_at
) VALUES
 ('64440000-0000-0000-0000-000000000101','64440000-0000-0000-0000-000000000501','64440000-0000-0000-0000-000000000402',1000,0,'A debit','NGN',NOW()),
 ('64440000-0000-0000-0000-000000000101','64440000-0000-0000-0000-000000000501','64440000-0000-0000-0000-000000000401',0,1000,'A credit','NGN',NOW()),
 ('64440000-0000-0000-0000-000000000102','64440000-0000-0000-0000-000000000502','64440000-0000-0000-0000-000000000403',1000,0,'B debit','NGN',NOW())
ON CONFLICT DO NOTHING;

SELECT set_config('request.jwt.claims',json_build_object('sub','64440000-0000-0000-0000-000000000203','role','authenticated')::TEXT,FALSE);
SET LOCAL ROLE authenticated;
DO $accounting_staff_denied$
BEGIN
  IF (SELECT count(*) FROM public.accounts) <> 0
     OR (SELECT count(*) FROM public.journal_entries) <> 0
     OR (SELECT count(*) FROM public.journal_lines) <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff can read accounting ledger data';
  END IF;
  BEGIN
    INSERT INTO public.accounts (business_id,code,name,type)
    VALUES ('64440000-0000-0000-0000-000000000101','9999','Unauthorized','asset');
    RAISE EXCEPTION 'TEST FAIL: ordinary staff inserted chart account directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct chart account writes denied';
  END;
  BEGIN
    PERFORM public.create_chart_account('64440000-0000-0000-0000-000000000101','9998','Unauthorized','asset',0);
    RAISE EXCEPTION 'TEST FAIL: ordinary staff created chart account via RPC';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: chart account RPC requires finance role';
  END;
  BEGIN
    PERFORM public.create_journal_entry_with_lines(
      '64440000-0000-0000-0000-000000000101',CURRENT_DATE,NULL,'Unauthorized','NGN',
      '[{"account_id":"64440000-0000-0000-0000-000000000402","debit":100,"credit":0},{"account_id":"64440000-0000-0000-0000-000000000401","debit":0,"credit":100}]'::JSONB
    );
    RAISE EXCEPTION 'TEST FAIL: ordinary staff posted journal entry';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: journal entry RPC requires finance role';
  END;
END
$accounting_staff_denied$;
RESET ROLE;

SELECT set_config('request.jwt.claims',json_build_object('sub','64440000-0000-0000-0000-000000000204','role','authenticated')::TEXT,FALSE);
SET LOCAL ROLE authenticated;
DO $accounting_foreign_tenant$
BEGIN
  IF (SELECT count(*) FROM public.accounts) <> 1
     OR (SELECT count(*) FROM public.journal_entries) <> 1
     OR (SELECT count(*) FROM public.journal_lines) <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: foreign accounting manager tenant isolation failed';
  END IF;
  RAISE NOTICE 'PASS: accounting manager sees only own business ledger';
END
$accounting_foreign_tenant$;
RESET ROLE;

SELECT set_config('request.jwt.claims',json_build_object('sub','64440000-0000-0000-0000-000000000202','role','authenticated')::TEXT,FALSE);
SET LOCAL ROLE authenticated;
DO $accounting_manager_workflow$
DECLARE v_account UUID; v_entry UUID;
BEGIN
  IF (SELECT count(*) FROM public.accounts) <> 2
     OR (SELECT count(*) FROM public.journal_entries) <> 1
     OR (SELECT count(*) FROM public.journal_lines) <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: finance manager cannot read business ledger';
  END IF;
  BEGIN
    UPDATE public.accounts SET name='Tampered cash'
    WHERE id='64440000-0000-0000-0000-000000000401';
    RAISE EXCEPTION 'TEST FAIL: manager updated chart account directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct chart account updates denied';
  END;
  v_account := public.create_chart_account(
    '64440000-0000-0000-0000-000000000101','6100','Consulting Expense','expense',0
  );
  IF NOT EXISTS (SELECT 1 FROM public.accounts WHERE id=v_account AND code='6100') THEN
    RAISE EXCEPTION 'TEST FAIL: guarded chart account creation failed';
  END IF;
  BEGIN
    PERFORM public.create_chart_account(
      '64440000-0000-0000-0000-000000000101','6100','Duplicate Account','expense',0
    );
    RAISE EXCEPTION 'TEST FAIL: duplicate chart account code accepted';
  EXCEPTION WHEN unique_violation THEN
    RAISE NOTICE 'PASS: duplicate chart account code rejected';
  END;
  v_entry := public.create_journal_entry_with_lines(
    '64440000-0000-0000-0000-000000000101',CURRENT_DATE,'MANUAL-TEST','Balanced manual journal','NGN',
    jsonb_build_array(
      jsonb_build_object('account_id',v_account,'debit',2500,'credit',0,'description','Expense debit','currency','NGN'),
      jsonb_build_object('account_id','64440000-0000-0000-0000-000000000401','debit',0,'credit',2500,'description','Cash credit','currency','NGN')
    )
  );
  IF NOT EXISTS (SELECT 1 FROM public.journal_entries WHERE id=v_entry AND status='posted')
     OR (SELECT count(*) FROM public.journal_lines WHERE journal_entry_id=v_entry) <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: balanced journal entry was not atomically posted';
  END IF;
  BEGIN
    PERFORM public.create_journal_entry_with_lines(
      '64440000-0000-0000-0000-000000000101',CURRENT_DATE,NULL,'Unbalanced journal','NGN',
      '[{"account_id":"64440000-0000-0000-0000-000000000402","debit":100,"credit":0},{"account_id":"64440000-0000-0000-0000-000000000401","debit":0,"credit":90}]'::JSONB
    );
    RAISE EXCEPTION 'TEST FAIL: unbalanced journal entry accepted';
  EXCEPTION WHEN invalid_parameter_value THEN
    RAISE NOTICE 'PASS: unbalanced journal entry rejected';
  END;
  BEGIN
    PERFORM public.create_journal_entry_with_lines(
      '64440000-0000-0000-0000-000000000101',CURRENT_DATE,NULL,'Cross-business account','NGN',
      '[{"account_id":"64440000-0000-0000-0000-000000000403","debit":100,"credit":0},{"account_id":"64440000-0000-0000-0000-000000000401","debit":0,"credit":100}]'::JSONB
    );
    RAISE EXCEPTION 'TEST FAIL: cross-business ledger account accepted';
  EXCEPTION WHEN invalid_parameter_value THEN
    RAISE NOTICE 'PASS: cross-business ledger account rejected';
  END;
END
$accounting_manager_workflow$;
RESET ROLE;

DO $accounting_privilege_audit$
BEGIN
  IF has_table_privilege('authenticated','public.accounts','INSERT')
     OR has_table_privilege('authenticated','public.journal_entries','INSERT')
     OR has_table_privilege('authenticated','public.journal_lines','INSERT')
     OR has_table_privilege('authenticated','public.journal_entries','UPDATE')
     OR has_table_privilege('authenticated','public.journal_lines','DELETE') THEN
    RAISE EXCEPTION 'TEST FAIL: direct ledger DML privilege remains';
  END IF;
  IF has_function_privilege('authenticated','public.avenize_post_journal_entry(uuid,date,text,jsonb,text,text,uuid,text,text)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: internal journal posting primitive is exposed to browser clients';
  END IF;
  IF (SELECT count(*) FROM public.finance_record_actions WHERE record_type IN ('chart_account','journal_entry')) <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: chart account and journal creation audit is incomplete';
  END IF;
  RAISE NOTICE 'PASS: ledger writes are private, guarded and audited';
END
$accounting_privilege_audit$;

ROLLBACK;
