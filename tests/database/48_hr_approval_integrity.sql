-- HR approval and leave-balance integrity regression.
BEGIN;

DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  FOR trigger_row IN
    SELECT t.tgname FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='businesses'
      AND NOT t.tgisinternal AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;

  INSERT INTO public.organizations(id,name)
  VALUES ('e8000000-0000-7000-8000-000000000001','HR Approval Integrity Org')
  ON CONFLICT(id) DO NOTHING;

  INSERT INTO public.businesses(id,name,organization_id)
  VALUES
    ('e8000000-0000-7000-8000-000000000002','HR Integrity A','e8000000-0000-7000-8000-000000000001'),
    ('e8000000-0000-7000-8000-000000000003','HR Integrity B','e8000000-0000-7000-8000-000000000001')
  ON CONFLICT(id) DO NOTHING;

  INSERT INTO auth.users(id,email) VALUES
    ('e8000000-0000-7000-8000-000000000004','hr-employee@probe.test'),
    ('e8000000-0000-7000-8000-000000000005','hr-manager@probe.test'),
    ('e8000000-0000-7000-8000-000000000006','hr-foreign-manager@probe.test'),
    ('e8000000-0000-7000-8000-000000000007','hr-owner@probe.test')
  ON CONFLICT(id) DO NOTHING;

  INSERT INTO public.staff(id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active)
  VALUES
    ('e8000000-0000-7000-8000-000000000008','e8000000-0000-7000-8000-000000000002','e8000000-0000-7000-8000-000000000004','HR Employee','HR Employee','hr-employee@probe.test','staff','staff',true,true),
    ('e8000000-0000-7000-8000-000000000009','e8000000-0000-7000-8000-000000000002','e8000000-0000-7000-8000-000000000005','HR Manager','HR Manager','hr-manager@probe.test','manager','staff',true,true),
    ('e8000000-0000-7000-8000-000000000010','e8000000-0000-7000-8000-000000000003','e8000000-0000-7000-8000-000000000006','Foreign Manager','Foreign Manager','hr-foreign-manager@probe.test','manager','staff',true,true),
    ('e8000000-0000-7000-8000-000000000011','e8000000-0000-7000-8000-000000000002','e8000000-0000-7000-8000-000000000007','HR Owner','HR Owner','hr-owner@probe.test','owner','staff',true,true)
  ON CONFLICT(id) DO NOTHING;

  INSERT INTO public.leave_types(id,business_id,code,name,days_per_year,is_active)
  VALUES ('e8000000-0000-7000-8000-000000000012','e8000000-0000-7000-8000-000000000002','HRINT','Integrity Leave',20,true)
  ON CONFLICT(id) DO NOTHING;

  INSERT INTO public.expense_claims(id,business_id,staff_id,amount,description,expense_date,status)
  VALUES
    ('e8000000-0000-7000-8000-000000000013','e8000000-0000-7000-8000-000000000002','e8000000-0000-7000-8000-000000000008',100,'approval probe',current_date,'pending'),
    ('e8000000-0000-7000-8000-000000000014','e8000000-0000-7000-8000-000000000002','e8000000-0000-7000-8000-000000000008',200,'rejection probe',current_date,'pending')
  ON CONFLICT(id) DO NOTHING;

  FOR trigger_row IN
    SELECT t.tgname FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='businesses'
      AND NOT t.tgisinternal AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
END;
$fixture$;

DO $privileges$
BEGIN
  IF NOT has_table_privilege('authenticated','public.leave_requests','SELECT')
     OR has_table_privilege('authenticated','public.leave_requests','INSERT')
     OR has_table_privilege('authenticated','public.leave_requests','UPDATE')
     OR has_table_privilege('authenticated','public.leave_requests','DELETE') THEN
    RAISE EXCEPTION 'leave_requests direct privileges are not read-only';
  END IF;
  IF NOT has_table_privilege('authenticated','public.leave_balances','SELECT')
     OR has_table_privilege('authenticated','public.leave_balances','INSERT')
     OR has_table_privilege('authenticated','public.leave_balances','UPDATE')
     OR has_table_privilege('authenticated','public.leave_balances','DELETE') THEN
    RAISE EXCEPTION 'leave_balances direct privileges are not read-only';
  END IF;
  IF NOT has_table_privilege('authenticated','public.expense_claims','SELECT')
     OR has_table_privilege('authenticated','public.expense_claims','INSERT')
     OR has_table_privilege('authenticated','public.expense_claims','UPDATE')
     OR has_table_privilege('authenticated','public.expense_claims','DELETE') THEN
    RAISE EXCEPTION 'expense_claims direct privileges are not read-only';
  END IF;
  IF has_table_privilege('anon','public.leave_requests','SELECT')
     OR has_table_privilege('anon','public.leave_balances','SELECT')
     OR has_table_privilege('anon','public.expense_claims','SELECT') THEN
    RAISE EXCEPTION 'anon retains direct read access to HR records';
  END IF;
  IF has_function_privilege('authenticated','public.update_leave_balance(uuid,uuid,numeric,text)','EXECUTE')
     OR has_function_privilege('anon','public.update_leave_balance(uuid,uuid,numeric,text)','EXECUTE') THEN
    RAISE EXCEPTION 'legacy generic leave balance mutator remains executable';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='leave_requests'
      AND policyname IN (
        'Leave requests same business','Staff access own leave_requests',
        'Staff can create leave requests','Staff can update own pending requests',
        'Admins can manage all leave requests'
      )
  ) THEN
    RAISE EXCEPTION 'legacy leave request write policy remains';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='leave_balances'
      AND policyname='Admins can manage balances'
  ) THEN
    RAISE EXCEPTION 'legacy leave balance write policy remains';
  END IF;
  IF NOT has_function_privilege('authenticated','public.submit_leave_request(uuid,uuid,date,date,boolean,text,text)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.submit_expense_claim(uuid,uuid,numeric,text,text,date,text[])','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.reject_leave_request(uuid,uuid,text)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.reject_expense_claim(uuid,uuid,text)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.mark_expense_claim_reimbursed(uuid,uuid)','EXECUTE')
     OR has_function_privilege('anon','public.submit_leave_request(uuid,uuid,date,date,boolean,text,text)','EXECUTE')
     OR has_function_privilege('anon','public.submit_expense_claim(uuid,uuid,numeric,text,text,date,text[])','EXECUTE')
     OR has_function_privilege('anon','public.reject_leave_request(uuid,uuid,text)','EXECUTE')
     OR has_function_privilege('anon','public.reject_expense_claim(uuid,uuid,text)','EXECUTE')
     OR has_function_privilege('anon','public.mark_expense_claim_reimbursed(uuid,uuid)','EXECUTE')
     OR has_function_privilege('authenticated','public.update_leave_balance(uuid,uuid,numeric,text)','EXECUTE')
     OR has_function_privilege('anon','public.update_leave_balance(uuid,uuid,numeric,text)','EXECUTE') THEN
    RAISE EXCEPTION 'HR lifecycle RPC grants are not authenticated-only';
  END IF;
END;
$privileges$;

DO $journey$
DECLARE
  v_leave_id uuid;
  v_leave_status text;
  v_used numeric;
  v_pending numeric;
  v_expense_status text;
  v_rejected_by uuid;
  v_expense_id uuid;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','e8000000-0000-7000-8000-000000000004','role','authenticated')::text,true);

  SELECT (public.submit_expense_claim(
    'e8000000-0000-7000-8000-000000000008',
    NULL, 150, 'NGN', 'employee submission probe', current_date, ARRAY[]::text[]
  )).id INTO v_expense_id;
  SELECT status INTO v_expense_status FROM public.expense_claims WHERE id = v_expense_id;
  IF v_expense_status <> 'pending' THEN
    RAISE EXCEPTION 'expense submission RPC did not force pending state';
  END IF;

  SELECT (public.submit_leave_request(
    'e8000000-0000-7000-8000-000000000008',
    'e8000000-0000-7000-8000-000000000012',
    current_date + 10, current_date + 11, false, NULL, 'two-day leave test'
  )).id INTO v_leave_id;

  SELECT pending_days INTO v_pending
  FROM public.leave_balances
  WHERE staff_id='e8000000-0000-7000-8000-000000000008'
    AND leave_type_id='e8000000-0000-7000-8000-000000000012'
    AND year=EXTRACT(YEAR FROM current_date + 10)::integer;
  IF v_pending <> 2 THEN
    RAISE EXCEPTION 'leave submission and pending balance were not atomic: %',v_pending;
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','e8000000-0000-7000-8000-000000000005','role','authenticated')::text,true);
  PERFORM public.approve_leave_request(v_leave_id,'e8000000-0000-7000-8000-000000000009',NULL);

  SELECT status INTO v_leave_status FROM public.leave_requests WHERE id=v_leave_id;
  SELECT used_days,pending_days INTO v_used,v_pending
  FROM public.leave_balances
  WHERE staff_id='e8000000-0000-7000-8000-000000000008'
    AND leave_type_id='e8000000-0000-7000-8000-000000000012'
    AND year=EXTRACT(YEAR FROM current_date + 10)::integer;
  IF v_leave_status <> 'approved' OR v_used <> 2 OR v_pending <> 0 THEN
    RAISE EXCEPTION 'leave approval did not atomically move pending days to used days';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','e8000000-0000-7000-8000-000000000004','role','authenticated')::text,true);
  SELECT (public.submit_leave_request(
    'e8000000-0000-7000-8000-000000000008',
    'e8000000-0000-7000-8000-000000000012',
    current_date + 20, current_date + 20, true, 'morning', 'half-day reject test'
  )).id INTO v_leave_id;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','e8000000-0000-7000-8000-000000000006','role','authenticated')::text,true);
  BEGIN
    PERFORM public.reject_leave_request(v_leave_id,'e8000000-0000-7000-8000-000000000010','foreign business');
    RAISE EXCEPTION 'cross-business leave rejection unexpectedly succeeded';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','e8000000-0000-7000-8000-000000000005','role','authenticated')::text,true);
  PERFORM public.reject_leave_request(v_leave_id,'e8000000-0000-7000-8000-000000000009','not enough coverage');

  SELECT status,rejected_by INTO v_leave_status,v_rejected_by
  FROM public.leave_requests WHERE id=v_leave_id;
  SELECT pending_days INTO v_pending
  FROM public.leave_balances
  WHERE staff_id='e8000000-0000-7000-8000-000000000008'
    AND leave_type_id='e8000000-0000-7000-8000-000000000012'
    AND year=EXTRACT(YEAR FROM current_date + 20)::integer;
  IF v_leave_status <> 'rejected'
     OR v_rejected_by <> 'e8000000-0000-7000-8000-000000000009'
     OR v_pending <> 0 THEN
    RAISE EXCEPTION 'leave rejection did not record authority and release pending balance';
  END IF;

  PERFORM public.approve_expense_claim(
    v_expense_id,
    'e8000000-0000-7000-8000-000000000009',
    'approved by manager'
  );
  SELECT status INTO v_expense_status
  FROM public.expense_claims WHERE id=v_expense_id;
  IF v_expense_status <> 'approved' THEN
    RAISE EXCEPTION 'expense approval did not transition to approved';
  END IF;

  BEGIN
    PERFORM public.mark_expense_claim_reimbursed(
      v_expense_id,
      'e8000000-0000-7000-8000-000000000009'
    );
    RAISE EXCEPTION 'manager unexpectedly reimbursed an expense claim';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','e8000000-0000-7000-8000-000000000007','role','authenticated')::text,true);
  PERFORM public.mark_expense_claim_reimbursed(
    v_expense_id,
    'e8000000-0000-7000-8000-000000000011'
  );
  SELECT status INTO v_expense_status
  FROM public.expense_claims WHERE id=v_expense_id;
  IF v_expense_status <> 'reimbursed' THEN
    RAISE EXCEPTION 'owner reimbursement transition failed';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','e8000000-0000-7000-8000-000000000005','role','authenticated')::text,true);
  PERFORM public.reject_expense_claim(
    'e8000000-0000-7000-8000-000000000014',
    'e8000000-0000-7000-8000-000000000009',
    'receipt is incomplete'
  );
  SELECT status,rejected_by INTO v_expense_status,v_rejected_by
  FROM public.expense_claims WHERE id='e8000000-0000-7000-8000-000000000014';
  IF v_expense_status <> 'rejected'
     OR v_rejected_by <> 'e8000000-0000-7000-8000-000000000009' THEN
    RAISE EXCEPTION 'expense rejection did not persist actor and state';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','e8000000-0000-7000-8000-000000000006','role','authenticated')::text,true);
  BEGIN
    PERFORM public.approve_expense_claim(
      v_expense_id,
      'e8000000-0000-7000-8000-000000000010',
      NULL
    );
    RAISE EXCEPTION 'cross-business expense approval unexpectedly succeeded';
  EXCEPTION WHEN SQLSTATE '42501' OR SQLSTATE '55000' THEN
    NULL;
  END;
END;
$journey$;


-- The mobile scanner correctly flags the UI's isAdmin branch as non-authoritative.
-- Prove that the database, not the UI, enforces the corresponding read boundary.
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub','e8000000-0000-7000-8000-000000000006','role','authenticated')::text,
  true
);
SET LOCAL ROLE authenticated;
DO $leave_read_isolation$
DECLARE
  v_visible integer;
BEGIN
  SELECT count(*) INTO v_visible
  FROM public.leave_requests
  WHERE staff_id = 'e8000000-0000-7000-8000-000000000008'
    AND start_date = current_date + 10;

  IF v_visible <> 0 THEN
    RAISE EXCEPTION 'HR leave read isolation: cross-business manager can read another tenant (%)', v_visible;
  END IF;
END;
$leave_read_isolation$;
RESET ROLE;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub','e8000000-0000-7000-8000-000000000005','role','authenticated')::text,
  true
);
SET LOCAL ROLE authenticated;
DO $leave_read_authorized$
DECLARE
  v_visible integer;
BEGIN
  SELECT count(*) INTO v_visible
  FROM public.leave_requests
  WHERE staff_id = 'e8000000-0000-7000-8000-000000000008'
    AND start_date = current_date + 10;

  IF v_visible <> 1 THEN
    RAISE EXCEPTION 'HR leave read isolation: same-business manager cannot read the pending request (%)', v_visible;
  END IF;
END;
$leave_read_authorized$;
RESET ROLE;


-- Expense claim visibility is also enforced by RLS, not the UI's admin flag.
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub','e8000000-0000-7000-8000-000000000006','role','authenticated')::text,
  true
);
SET LOCAL ROLE authenticated;
DO $expense_read_foreign$
DECLARE
  v_visible integer;
BEGIN
  SELECT count(*) INTO v_visible
  FROM public.expense_claims
  WHERE staff_id = 'e8000000-0000-7000-8000-000000000008'
    AND description = 'employee submission probe';

  IF v_visible <> 0 THEN
    RAISE EXCEPTION 'HR expense read isolation: cross-business manager can read another tenant (%)', v_visible;
  END IF;
END;
$expense_read_foreign$;
RESET ROLE;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub','e8000000-0000-7000-8000-000000000005','role','authenticated')::text,
  true
);
SET LOCAL ROLE authenticated;
DO $expense_read_manager$
DECLARE
  v_visible integer;
BEGIN
  SELECT count(*) INTO v_visible
  FROM public.expense_claims
  WHERE staff_id = 'e8000000-0000-7000-8000-000000000008'
    AND description = 'employee submission probe';

  IF v_visible <> 1 THEN
    RAISE EXCEPTION 'HR expense read isolation: same-business manager cannot read the pending claim (%)', v_visible;
  END IF;
END;
$expense_read_manager$;
RESET ROLE;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub','e8000000-0000-7000-8000-000000000004','role','authenticated')::text,
  true
);
SET LOCAL ROLE authenticated;
DO $expense_read_owner$
DECLARE
  v_visible integer;
BEGIN
  SELECT count(*) INTO v_visible
  FROM public.expense_claims
  WHERE staff_id = 'e8000000-0000-7000-8000-000000000008'
    AND description = 'employee submission probe';

  IF v_visible <> 1 THEN
    RAISE EXCEPTION 'HR expense read isolation: employee cannot read own claim (%)', v_visible;
  END IF;
END;
$expense_read_owner$;
RESET ROLE;

ROLLBACK;
