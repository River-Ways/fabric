-- A tenant member without a finance approval role must not record payments.
-- This guards the role regression introduced when the 2026-10-03 replacement
-- retained business scope but dropped the owner/admin/manager authorization.
BEGIN;

DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  FOR trigger_row IN
    SELECT t.tgname
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public'
       AND c.relname = 'businesses'
       AND NOT t.tgisinternal
       AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;

  INSERT INTO public.organizations (id, name)
  VALUES ('e9000000-0000-7000-8000-000000000001', 'Invoice Payment Role Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e9000000-0000-7000-8000-000000000002', 'Invoice Payment Role Business A',
     'e9000000-0000-7000-8000-000000000001'),
    ('e9000000-0000-7000-8000-000000000008', 'Invoice Payment Role Business B',
     'e9000000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email)
  VALUES
    ('e9000000-0000-7000-8000-000000000003', 'invoice-manager@probe.test'),
    ('e9000000-0000-7000-8000-000000000004', 'invoice-staff@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (
    id, business_id, user_id, name, full_name, email,
    role, member_kind, active, is_active
  )
  VALUES
    ('e9000000-0000-7000-8000-000000000005',
     'e9000000-0000-7000-8000-000000000002',
     'e9000000-0000-7000-8000-000000000003',
     'Invoice Manager', 'Invoice Manager', 'invoice-manager@probe.test',
     'manager', 'staff', true, true),
    ('e9000000-0000-7000-8000-000000000006',
     'e9000000-0000-7000-8000-000000000002',
     'e9000000-0000-7000-8000-000000000004',
     'Invoice Staff', 'Invoice Staff', 'invoice-staff@probe.test',
     'staff', 'staff', true, true),
    ('e9000000-0000-7000-8000-000000000009',
     'e9000000-0000-7000-8000-000000000008',
     'e9000000-0000-7000-8000-000000000003',
     'Invoice Manager Other Business', 'Invoice Manager Other Business',
     'invoice-manager@probe.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.invoices (
    id, business_id, client_name, total, amount_paid, balance,
    status, issue_date, invoice_number
  )
  VALUES (
    'e9000000-0000-7000-8000-000000000007',
    'e9000000-0000-7000-8000-000000000002',
    'Payment Role Probe', 100, 0, 100, 'sent', CURRENT_DATE, 'PAYROLE-001'
  )
  ON CONFLICT (id) DO NOTHING;

  FOR trigger_row IN
    SELECT t.tgname
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public'
       AND c.relname = 'businesses'
       AND NOT t.tgisinternal
       AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
END
$fixture$;

-- Ordinary staff must be denied before any invoice or payment mutation.
SET LOCAL ROLE authenticated;
DO $denied$
DECLARE
  v_result JSONB;
  v_create_result JSONB;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000004',
                      'role', 'authenticated')::text,
    false
  );

  v_result := public.record_invoice_payment(
    'e9000000-0000-7000-8000-000000000007',
    10,
    'manual',
    'PAYROLE-STAFF-1'
  );

  IF COALESCE((v_result->>'ok')::boolean, false)
     OR v_result->>'error' IS DISTINCT FROM 'NOT_AUTHORIZED' THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff payment attempt was not denied: %', v_result;
  END IF;

  v_create_result := public.create_invoice(
    p_client_name => 'Unauthorized Invoice Probe',
    p_items => '[{"description":"probe","quantity":1,"unit_price":10}]'::jsonb,
    p_invoice_number => 'PAYROLE-CREATE-001'
  );
  IF COALESCE((v_create_result->>'ok')::boolean, false)
     OR v_create_result->>'error' IS DISTINCT FROM 'NOT_AUTHORIZED' THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff invoice creation was not denied: %', v_create_result;
  END IF;
END
$denied$;
RESET ROLE;

DO $no_staff_mutation$
DECLARE
  v_paid NUMERIC;
  v_count INTEGER;
  v_invoice_count INTEGER;
BEGIN
  SELECT amount_paid INTO v_paid
    FROM public.invoices
   WHERE id = 'e9000000-0000-7000-8000-000000000007';

  SELECT count(*) INTO v_count
    FROM public.payments
   WHERE reference = 'PAYROLE-STAFF-1';

  SELECT count(*) INTO v_invoice_count
    FROM public.invoices
   WHERE invoice_number = 'PAYROLE-CREATE-001';

  IF v_paid IS DISTINCT FROM 0::numeric OR v_count <> 0 OR v_invoice_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: denied staff attempt changed finance state';
  END IF;
END
$no_staff_mutation$;

-- Invalid payment rails are rejected before any ledger mutation.
SET LOCAL ROLE authenticated;
DO $invalid_method_denied$
DECLARE
  v_result JSONB;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000003',
                      'role', 'authenticated')::text,
    false
  );

  v_result := public.record_invoice_payment(
    'e9000000-0000-7000-8000-000000000007',
    10,
    'not-a-payment-method',
    'PAYROLE-INVALID-METHOD',
    'e9000000-0000-7000-8000-000000000002'
  );

  IF v_result->>'error' IS DISTINCT FROM 'INVALID_PAYMENT_METHOD' THEN
    RAISE EXCEPTION 'TEST FAIL: invalid payment method was not rejected: %', v_result;
  END IF;
END
$invalid_method_denied$;
RESET ROLE;

DO $invalid_method_no_mutation$
DECLARE
  v_paid NUMERIC;
  v_count INTEGER;
BEGIN
  SELECT amount_paid INTO v_paid
    FROM public.invoices
   WHERE id = 'e9000000-0000-7000-8000-000000000007';

  SELECT count(*) INTO v_count
    FROM public.payments
   WHERE reference = 'PAYROLE-INVALID-METHOD';

  IF v_paid IS DISTINCT FROM 0::numeric OR v_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: invalid payment method changed finance state';
  END IF;
END
$invalid_method_no_mutation$;

-- The intended manager role remains able to record a valid payment.
SET LOCAL ROLE authenticated;
DO $manager_allowed$
DECLARE
  v_result JSONB;
  v_create_result JSONB;
  v_retry JSONB;
  v_conflict JSONB;
  v_ambiguous JSONB;
  v_ambiguous_create JSONB;
  v_wrong_business JSONB;
  v_paystack_missing_reference JSONB;
  v_flutterwave_missing_reference JSONB;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e9000000-0000-7000-8000-000000000003',
                      'role', 'authenticated')::text,
    false
  );

  -- Gateway settlements need a stable provider reference for replay safety.
  v_paystack_missing_reference := public.record_invoice_payment(
    'e9000000-0000-7000-8000-000000000007',
    10,
    'paystack',
    NULL,
    'e9000000-0000-7000-8000-000000000002'
  );
  IF v_paystack_missing_reference->>'error' IS DISTINCT FROM 'PAYMENT_REFERENCE_REQUIRED' THEN
    RAISE EXCEPTION 'TEST FAIL: Paystack payment without a provider reference was not denied: %', v_paystack_missing_reference;
  END IF;

  v_flutterwave_missing_reference := public.record_invoice_payment(
    'e9000000-0000-7000-8000-000000000007',
    10,
    'flutterwave',
    NULL,
    'e9000000-0000-7000-8000-000000000002'
  );
  IF v_flutterwave_missing_reference->>'error' IS DISTINCT FROM 'PAYMENT_REFERENCE_REQUIRED' THEN
    RAISE EXCEPTION 'TEST FAIL: Flutterwave payment without a provider reference was not denied: %', v_flutterwave_missing_reference;
  END IF;

  -- A multi-business identity must not inherit an arbitrary first membership.
  v_ambiguous := public.record_invoice_payment(
    'e9000000-0000-7000-8000-000000000007',
    25,
    'BANK_TRANSFER',
    'PAYROLE-AMBIGUOUS'
  );
  IF v_ambiguous->>'error' IS DISTINCT FROM 'NOT_AUTHORIZED' THEN
    RAISE EXCEPTION 'TEST FAIL: ambiguous multi-business payment was not denied: %', v_ambiguous;
  END IF;

  v_ambiguous_create := public.create_invoice(
    p_client_name => 'Ambiguous Business Invoice',
    p_items => '[{"description":"probe","quantity":1,"unit_price":10}]'::jsonb,
    p_invoice_number => 'PAYROLE-AMBIGUOUS-CREATE'
  );
  IF v_ambiguous_create->>'error' IS DISTINCT FROM 'NOT_AUTHORIZED' THEN
    RAISE EXCEPTION 'TEST FAIL: ambiguous multi-business invoice was not denied: %', v_ambiguous_create;
  END IF;

  v_wrong_business := public.create_invoice(
    p_client_name => 'Wrong Business Invoice',
    p_items => '[{"description":"probe","quantity":1,"unit_price":10}]'::jsonb,
    p_invoice_number => 'PAYROLE-WRONG-BUSINESS',
    p_business_id => 'e9000000-0000-7000-8000-000000000008'
  );
  IF v_wrong_business->>'error' IS DISTINCT FROM 'NOT_AUTHORIZED' THEN
    RAISE EXCEPTION 'TEST FAIL: staff role in the selected business was not enforced: %', v_wrong_business;
  END IF;

  v_result := public.record_invoice_payment(
    'e9000000-0000-7000-8000-000000000007',
    25,
    'BANK_TRANSFER',
    repeat('R', 260),
    'e9000000-0000-7000-8000-000000000002'
  );

  IF COALESCE((v_result->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: manager payment was refused: %', v_result;
  END IF;

  v_create_result := public.create_invoice(
    p_client_name => 'Authorized Manager Invoice',
    p_items => '[{"description":"consulting","quantity":1,"unit_price":10}]'::jsonb,
    p_invoice_number => 'PAYROLE-CREATE-001',
    p_business_id => 'e9000000-0000-7000-8000-000000000002'
  );
  IF COALESCE((v_create_result->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: manager invoice creation was refused: %', v_create_result;
  END IF;

  v_retry := public.record_invoice_payment(
    'e9000000-0000-7000-8000-000000000007',
    25,
    'bank_transfer',
    repeat('R', 260),
    'e9000000-0000-7000-8000-000000000002'
  );
  IF COALESCE((v_retry->>'ok')::boolean, false) IS NOT TRUE
     OR COALESCE((v_retry->>'idempotent')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: same-reference retry was not idempotent: %', v_retry;
  END IF;

  v_conflict := public.record_invoice_payment(
    'e9000000-0000-7000-8000-000000000007',
    20,
    'bank_transfer',
    repeat('R', 260),
    'e9000000-0000-7000-8000-000000000002'
  );
  IF v_conflict->>'error' IS DISTINCT FROM 'PAYMENT_REFERENCE_CONFLICT' THEN
    RAISE EXCEPTION 'TEST FAIL: conflicting reference reuse was not rejected: %', v_conflict;
  END IF;
END
$manager_allowed$;
RESET ROLE;

DO $manager_persisted$
DECLARE
  v_paid NUMERIC;
  v_balance NUMERIC;
  v_count INTEGER;
  v_method TEXT;
  v_reference_length INTEGER;
  v_payment_status TEXT;
  v_paid_at TIMESTAMPTZ;
  v_created_total NUMERIC;
  v_created_items INTEGER;
BEGIN
  SELECT amount_paid, balance INTO v_paid, v_balance
    FROM public.invoices
   WHERE id = 'e9000000-0000-7000-8000-000000000007';

  SELECT count(*), max(payment_method), max(length(reference)), max(status), max(paid_at)
    INTO v_count, v_method, v_reference_length, v_payment_status, v_paid_at
    FROM public.payments
   WHERE invoice_id = 'e9000000-0000-7000-8000-000000000007'
     AND reference = repeat('R', 255);

  IF v_paid IS DISTINCT FROM 25::numeric
     OR v_balance IS DISTINCT FROM 75::numeric
     OR v_count <> 1
     OR v_method IS DISTINCT FROM 'bank_transfer'
     OR v_reference_length IS DISTINCT FROM 255
     OR v_payment_status IS DISTINCT FROM 'successful'
     OR v_paid_at IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: manager payment did not persist exactly once';
  END IF;

  SELECT total INTO v_created_total
    FROM public.invoices
   WHERE invoice_number = 'PAYROLE-CREATE-001'
     AND business_id = 'e9000000-0000-7000-8000-000000000002';

  SELECT count(*) INTO v_created_items
    FROM public.invoice_items ii
    JOIN public.invoices i ON i.id = ii.invoice_id
   WHERE i.invoice_number = 'PAYROLE-CREATE-001'
     AND i.business_id = 'e9000000-0000-7000-8000-000000000002';

  IF v_created_total IS DISTINCT FROM 10::numeric OR v_created_items <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: manager invoice and line item did not persist correctly';
  END IF;
END
$manager_persisted$;

ROLLBACK;
