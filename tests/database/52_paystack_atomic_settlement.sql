-- End-to-end database contract for the single Paystack settlement boundary.
-- Uses only deterministic fixtures and a transaction that is rolled back.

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
  VALUES ('e5200000-0000-7000-8000-000000000001', 'Paystack Settlement Probe')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES ('e5200000-0000-7000-8000-000000000002',
          'Paystack Settlement Probe', 'e5200000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email)
  VALUES ('e5200000-0000-7000-8000-000000000003', 'paystack-owner@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (
    id, business_id, user_id, name, full_name, email, role,
    member_kind, active, is_active
  ) VALUES (
    'e5200000-0000-7000-8000-000000000004',
    'e5200000-0000-7000-8000-000000000002',
    'e5200000-0000-7000-8000-000000000003',
    'Paystack Probe Owner', 'Paystack Probe Owner',
    'paystack-owner@probe.test', 'owner', 'staff', true, true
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
END;
$fixture$;

DO $test$
DECLARE
  v_settlement_oid oid;
  v_invoice_result jsonb;
  v_invoice_id uuid;
  v_first jsonb;
  v_retry jsonb;
  v_normalized_retry jsonb;
  v_mismatch jsonb;
  v_currency_mismatch jsonb;
  v_status text;
  v_legacy jsonb;
  v_subscription_first jsonb;
  v_subscription_retry jsonb;
  v_paid numeric;
  v_balance numeric;
  v_state text;
  v_count integer;
BEGIN
  v_settlement_oid := to_regprocedure(
    'public.settle_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb,text)'
  );
  IF v_settlement_oid IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: atomic settlement RPC signature is missing';
  END IF;
  IF has_function_privilege('anon', v_settlement_oid, 'EXECUTE')
     OR has_function_privilege('authenticated', v_settlement_oid, 'EXECUTE')
     OR NOT has_function_privilege('service_role', v_settlement_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: atomic settlement RPC grants are not service-role-only';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5200000-0000-7000-8000-000000000003', 'role', 'authenticated')::text,
    true
  );
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);

  v_invoice_result := public.create_invoice(
    'Atomic settlement invoice',
    '[{"description":"Probe item","quantity":1,"unit_price":50}]'::jsonb,
    0, false, 0.05, null, null, null, 'INV-PAYSTACK-PROBE',
    NOW() + INTERVAL '30 days', false, null, 'NGN', null,
    'e5200000-0000-7000-8000-000000000002'
  );
  IF COALESCE((v_invoice_result->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: could not create settlement invoice fixture: %', v_invoice_result;
  END IF;
  v_invoice_id := (v_invoice_result->>'invoice_id')::uuid;

  INSERT INTO public.payment_transactions (
    business_id, user_id, provider, provider_reference, kind, amount_cents,
    currency, status, metadata
  ) VALUES (
    'e5200000-0000-7000-8000-000000000002',
    'e5200000-0000-7000-8000-000000000003',
    'paystack', 'avz-atomic-invoice-probe', 'invoice', 2500,
    'NGN', 'pending', jsonb_build_object('invoice_id', v_invoice_id)
  );

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'service-role-probe', 'role', 'service_role')::text,
    true
  );
  PERFORM set_config('request.jwt.claim.role', 'service_role', true);

  v_first := public.settle_paystack_payment(
    'avz-atomic-invoice-probe', 2500, 2500, 'NGN', NOW(),
    '{"channel":"card","gateway_response":"Approved"}'::jsonb, 'webhook'
  );
  IF COALESCE((v_first->>'ok')::boolean, false) IS NOT TRUE
     OR COALESCE((v_first->>'idempotent')::boolean, true) IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: first invoice settlement did not complete: %', v_first;
  END IF;

  v_retry := public.settle_paystack_payment(
    'avz-atomic-invoice-probe', 2500, 2500, 'NGN', NOW(),
    '{"channel":"card"}'::jsonb, 'browser_return'
  );
  IF COALESCE((v_retry->>'ok')::boolean, false) IS NOT TRUE
     OR COALESCE((v_retry->>'idempotent')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: browser retry was not idempotent: %', v_retry;
  END IF;

  -- Completed retries must not turn a mismatched provider response into a
  -- successful idempotent acknowledgement, and must never downgrade success.
  v_mismatch := public.settle_paystack_payment(
    'avz-atomic-invoice-probe', 2501, 2501, 'NGN', NOW(),
    '{"channel":"card"}'::jsonb, 'reconciliation'
  );
  IF COALESCE(v_mismatch->>'error', '') <> 'AMOUNT_OR_CURRENCY_MISMATCH' THEN
    RAISE EXCEPTION 'TEST FAIL: completed retry accepted a different amount: %', v_mismatch;
  END IF;

  v_currency_mismatch := public.settle_paystack_payment(
    'avz-atomic-invoice-probe', 2500, 2500, 'USD', NOW(),
    '{"channel":"card"}'::jsonb, 'reconciliation'
  );
  IF COALESCE(v_currency_mismatch->>'error', '') <> 'AMOUNT_OR_CURRENCY_MISMATCH' THEN
    RAISE EXCEPTION 'TEST FAIL: completed retry accepted a different currency: %', v_currency_mismatch;
  END IF;

  v_normalized_retry := public.settle_paystack_payment(
    'avz-atomic-invoice-probe', 2500, 2500, ' ngn ', NOW(),
    '{"channel":"card"}'::jsonb, 'reconciliation'
  );
  IF COALESCE((v_normalized_retry->>'ok')::boolean, false) IS NOT TRUE
     OR COALESCE((v_normalized_retry->>'idempotent')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: normalized matching currency was not idempotent: %', v_normalized_retry;
  END IF;

  SELECT status, settlement_state INTO v_status, v_state
  FROM public.payment_transactions
  WHERE provider_reference = 'avz-atomic-invoice-probe';
  IF v_status IS DISTINCT FROM 'success' OR v_state IS DISTINCT FROM 'completed' THEN
    RAISE EXCEPTION 'TEST FAIL: mismatched completed retry changed ledger state (%, %)', v_status, v_state;
  END IF;

  SELECT amount_paid, balance INTO v_paid, v_balance
  FROM public.invoices WHERE id = v_invoice_id;
  IF v_paid IS DISTINCT FROM 25.00 OR v_balance IS DISTINCT FROM 25.00 THEN
    RAISE EXCEPTION 'TEST FAIL: partial invoice settlement was not applied exactly once (paid %, balance %)', v_paid, v_balance;
  END IF;
  IF (SELECT status FROM public.invoices WHERE id = v_invoice_id) IS DISTINCT FROM 'partially_paid' THEN
    RAISE EXCEPTION 'TEST FAIL: partial invoice status was not persisted';
  END IF;

  -- A distinct, valid payment settles the remaining balance.
  INSERT INTO public.payment_transactions (
    business_id, user_id, provider, provider_reference, kind, amount_cents,
    currency, status, metadata
  ) VALUES (
    'e5200000-0000-7000-8000-000000000002',
    'e5200000-0000-7000-8000-000000000003',
    'paystack', 'avz-atomic-invoice-probe-2', 'invoice', 2500,
    'NGN', 'pending', jsonb_build_object('invoice_id', v_invoice_id)
  );
  v_first := public.settle_paystack_payment(
    'avz-atomic-invoice-probe-2', 2500, 2500, 'NGN', NOW(),
    '{"channel":"card"}'::jsonb, 'webhook'
  );
  IF COALESCE((v_first->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: second invoice settlement did not complete: %', v_first;
  END IF;

  SELECT amount_paid, balance INTO v_paid, v_balance
  FROM public.invoices WHERE id = v_invoice_id;
  IF v_paid IS DISTINCT FROM 50.00 OR v_balance IS DISTINCT FROM 0.00
     OR (SELECT status FROM public.invoices WHERE id = v_invoice_id) IS DISTINCT FROM 'paid' THEN
    RAISE EXCEPTION 'TEST FAIL: invoice did not reach paid state after remaining balance (paid %, balance %)', v_paid, v_balance;
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM public.payments
  WHERE business_id = 'e5200000-0000-7000-8000-000000000002'
    AND idempotency_key = 'paystack:avz-atomic-invoice-probe';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: expected one accounting payment, found %', v_count;
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM public.payment_transactions
  WHERE provider_reference = 'avz-atomic-invoice-probe'
    AND status = 'success'
    AND settlement_state = 'completed';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: ledger did not finish in success/completed state';
  END IF;

  -- A success row produced by the former split-write handlers is ambiguous.
  -- The new path must quarantine it rather than applying a second credit.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5200000-0000-7000-8000-000000000003', 'role', 'authenticated')::text,
    true
  );
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);

  v_invoice_result := public.create_invoice(
    'Legacy ambiguous invoice',
    '[{"description":"Probe item","quantity":1,"unit_price":25}]'::jsonb,
    0, false, 0.05, null, null, null, 'INV-PAYSTACK-LEGACY',
    NOW() + INTERVAL '30 days', false, null, 'NGN', null,
    'e5200000-0000-7000-8000-000000000002'
  );
  v_invoice_id := (v_invoice_result->>'invoice_id')::uuid;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'service-role-probe', 'role', 'service_role')::text,
    true
  );
  PERFORM set_config('request.jwt.claim.role', 'service_role', true);

  INSERT INTO public.payment_transactions (
    business_id, user_id, provider, provider_reference, kind, amount_cents,
    currency, status, metadata
  ) VALUES (
    'e5200000-0000-7000-8000-000000000002',
    'e5200000-0000-7000-8000-000000000003',
    'paystack', 'avz-legacy-success-probe', 'invoice', 2500,
    'NGN', 'success', jsonb_build_object('invoice_id', v_invoice_id)
  );

  v_legacy := public.settle_paystack_payment(
    'avz-legacy-success-probe', 2500, 2500, 'NGN', NOW(),
    '{"channel":"card"}'::jsonb, 'reconciliation'
  );
  IF COALESCE((v_legacy->>'error') = 'MANUAL_RECONCILIATION_REQUIRED', false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: ambiguous legacy success was not quarantined: %', v_legacy;
  END IF;

  SELECT amount_paid INTO v_paid FROM public.invoices WHERE id = v_invoice_id;
  IF v_paid IS DISTINCT FROM 0.00 THEN
    RAISE EXCEPTION 'TEST FAIL: ambiguous legacy payment was automatically credited';
  END IF;

  SELECT settlement_state INTO STRICT v_state
  FROM public.payment_transactions
  WHERE provider_reference = 'avz-legacy-success-probe';
  IF v_state IS DISTINCT FROM 'needs_reconciliation' THEN
    RAISE EXCEPTION 'TEST FAIL: legacy success was not moved to needs_reconciliation';
  END IF;

  -- Subscription settlement uses the same idempotent ledger and accounting path.
  INSERT INTO public.payment_transactions (
    business_id, user_id, provider, provider_reference, kind, plan_code,
    billing_cycle, amount_cents, currency, status, metadata
  ) VALUES (
    'e5200000-0000-7000-8000-000000000002',
    'e5200000-0000-7000-8000-000000000003',
    'paystack', 'avz-atomic-subscription-probe', 'subscription_checkout',
    'starter', 'monthly', 10000, 'NGN', 'pending',
    '{"base_amount_cents":10000}'::jsonb
  );

  v_subscription_first := public.settle_paystack_payment(
    'avz-atomic-subscription-probe', 10000, 10000, 'NGN', NOW(),
    '{"channel":"card"}'::jsonb, 'webhook'
  );
  v_subscription_retry := public.settle_paystack_payment(
    'avz-atomic-subscription-probe', 10000, 10000, 'NGN', NOW(),
    '{"channel":"card"}'::jsonb, 'reconciliation'
  );
  IF COALESCE((v_subscription_first->>'ok')::boolean, false) IS NOT TRUE
     OR COALESCE((v_subscription_retry->>'idempotent')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: subscription settlement was not idempotent';
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM public.subscription_payments
  WHERE provider = 'paystack'
    AND provider_payment_id = 'avz-atomic-subscription-probe';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: expected one subscription payment, found %', v_count;
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM public.payments
  WHERE idempotency_key = 'paystack:avz-atomic-subscription-probe';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: expected one subscription accounting payment, found %', v_count;
  END IF;

  RAISE NOTICE 'PASS: atomic invoice/subscription settlement, duplicate retry, and legacy quarantine';
END;
$test$;

ROLLBACK;
