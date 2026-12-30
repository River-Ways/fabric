-- Runtime proof for the atomic settlement boundary.
-- All fixtures are isolated in this transaction and rolled back at the end.
BEGIN;

-- Serialize and fail closed on every fixed fixture identity/reference before
-- creating or settling anything. Never reuse a pre-existing customer/payment row.
DO $fixture_preflight$
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('avenize:atomic-provider-settlement-runtime-fixtures', 0));

  IF EXISTS (SELECT 1 FROM auth.users WHERE id = 'f4000000-0000-0000-0000-000000000001' OR lower(email) = 'atomic-service-role@avenize.test')
     OR EXISTS (SELECT 1 FROM public.organizations WHERE id = 'f1000000-0000-0000-0000-000000000001' OR name = 'Atomic Settlement Test Org')
     OR EXISTS (SELECT 1 FROM public.businesses WHERE id IN ('f2000000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000002') OR name IN ('Atomic Settlement Paystack','Atomic Settlement Paddle'))
     OR EXISTS (SELECT 1 FROM public.invoices WHERE id = 'f3000000-0000-0000-0000-000000000001' OR invoice_number = 'ATOMIC-INV-001')
     OR EXISTS (SELECT 1 FROM public.payment_transactions WHERE provider_reference IN ('ATOMIC-PAYSTACK-001','ATOMIC-PADDLE-001','ATOMIC-UNDERPAYMENT-001','ATOMIC-INVOICE-001','ATOMIC-PAYSTACK-OLDER-001'))
     OR EXISTS (SELECT 1 FROM public.payment_webhook_events WHERE (provider,event_id) IN (('paystack','atomic-test:paystack:001'),('paddle','atomic-test:paddle:001'),('paystack','atomic-test:underpayment:001'),('paystack','atomic-test:invoice:001'),('paystack','atomic-test:paystack:older:001')))
     OR EXISTS (SELECT 1 FROM public.payments WHERE provider_reference IN ('ATOMIC-PAYSTACK-001','ATOMIC-PADDLE-001','ATOMIC-UNDERPAYMENT-001','ATOMIC-INVOICE-001','ATOMIC-PAYSTACK-OLDER-001') OR reference IN ('ATOMIC-PAYSTACK-001','ATOMIC-PADDLE-001','ATOMIC-UNDERPAYMENT-001','ATOMIC-INVOICE-001','ATOMIC-PAYSTACK-OLDER-001'))
     OR EXISTS (SELECT 1 FROM public.subscription_payments WHERE provider_payment_id IN ('ATOMIC-PAYSTACK-001','ATOMIC-PADDLE-001','ATOMIC-UNDERPAYMENT-001','ATOMIC-INVOICE-001','ATOMIC-PAYSTACK-OLDER-001'))
     OR EXISTS (SELECT 1 FROM public.business_subscriptions WHERE business_id IN ('f2000000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000002'))
     OR EXISTS (SELECT 1 FROM public.business_entitlements WHERE business_id IN ('f2000000-0000-0000-0000-000000000001','f2000000-0000-0000-0000-000000000002')) THEN
    RAISE EXCEPTION 'Atomic provider settlement test fixture collision; refusing to touch pre-existing rows';
  END IF;
END;
$fixture_preflight$;

-- Canonical entitlement contract: one row per business with a JSONB feature
-- map. The legacy scalar feature column, if present, is compatibility-only
-- and must not be a required value for payment activation.
DO $entitlement_schema_contract$
DECLARE
  v_feature_required boolean;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = 'public'
       AND table_name = 'business_entitlements'
       AND column_name = 'features'
       AND data_type = 'jsonb'
  ) THEN
    RAISE EXCEPTION 'Canonical business_entitlements.features JSONB map is missing';
  END IF;

  SELECT is_nullable = 'NO'
    INTO v_feature_required
    FROM information_schema.columns
   WHERE table_schema = 'public'
     AND table_name = 'business_entitlements'
     AND column_name = 'feature';

  IF coalesce(v_feature_required, false) THEN
    RAISE EXCEPTION 'Legacy business_entitlements.feature must be nullable; plan access is stored in features JSONB';
  END IF;
  IF NOT EXISTS (
    SELECT 1
      FROM pg_index i
      JOIN pg_attribute a
        ON a.attrelid = i.indrelid
       AND a.attname = 'business_id'
       AND a.attnum = ANY(i.indkey)
     WHERE i.indrelid = 'public.business_entitlements'::regclass
       AND i.indisunique
       AND i.indnkeyatts = 1
       AND i.indkey[0] = a.attnum
  ) THEN
    RAISE EXCEPTION 'Canonical business_entitlements must enforce one entitlement row per business';
  END IF;
END;
$entitlement_schema_contract$;


DO $seed$
DECLARE
  r record;
BEGIN
  FOR r IN
    SELECT tgname FROM pg_trigger
    WHERE tgrelid = 'public.businesses'::regclass AND NOT tgisinternal
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', r.tgname);
  END LOOP;

  INSERT INTO auth.users (id, email) VALUES
    ('f4000000-0000-0000-0000-000000000001', 'atomic-service-role@avenize.test')
;

  INSERT INTO public.organizations (id, name) VALUES
    ('f1000000-0000-0000-0000-000000000001', 'Atomic Settlement Test Org')
;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('f2000000-0000-0000-0000-000000000001', 'Atomic Settlement Paystack', 'f1000000-0000-0000-0000-000000000001'),
    ('f2000000-0000-0000-0000-000000000002', 'Atomic Settlement Paddle', 'f1000000-0000-0000-0000-000000000001')
;

  FOR r IN
    SELECT tgname FROM pg_trigger
    WHERE tgrelid = 'public.businesses'::regclass AND NOT tgisinternal
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', r.tgname);
  END LOOP;
END;
$seed$;

INSERT INTO public.invoices (
  id, business_id, invoice_number, client_name, client_email, total, amount_paid, balance, status, issue_date
) VALUES (
  'f3000000-0000-0000-0000-000000000001',
  'f2000000-0000-0000-0000-000000000001',
  'ATOMIC-INV-001', 'Atomic Test Client', 'atomic-test@example.invalid',
  100, 0, 100, 'sent', CURRENT_DATE
);

INSERT INTO public.payment_transactions (
  business_id, provider, provider_reference, kind, plan_code, billing_cycle,
  amount_cents, currency, status, metadata
) VALUES
  ('f2000000-0000-0000-0000-000000000001', 'paystack', 'ATOMIC-PAYSTACK-001', 'subscription_checkout', 'team', 'monthly', 10000, 'NGN', 'processing', '{}'::jsonb),
  ('f2000000-0000-0000-0000-000000000002', 'paddle', 'ATOMIC-PADDLE-001', 'subscription_checkout', 'starter', 'monthly', 10000, 'USD', 'processing', '{}'::jsonb),
  ('f2000000-0000-0000-0000-000000000002', 'paystack', 'ATOMIC-UNDERPAYMENT-001', 'subscription_checkout', 'starter', 'monthly', 10000, 'NGN', 'processing', '{}'::jsonb),
  ('f2000000-0000-0000-0000-000000000001', 'paystack', 'ATOMIC-INVOICE-001', 'invoice', NULL, 'monthly', 10000, 'NGN', 'processing', jsonb_build_object('invoice_id', 'f3000000-0000-0000-0000-000000000001'));
 
-- A delayed, older payment must not roll the active subscription back to an
-- earlier plan after a newer payment has already settled.
INSERT INTO public.payment_transactions (
  business_id, provider, provider_reference, kind, plan_code, billing_cycle,
  amount_cents, currency, status, metadata
) VALUES (
  'f2000000-0000-0000-0000-000000000001', 'paystack', 'ATOMIC-PAYSTACK-OLDER-001',
  'subscription_checkout', 'starter', 'monthly', 5000, 'NGN', 'processing', '{}'::jsonb
);

-- A legacy accounting row may already exist from an older non-atomic path.
-- Settlement must reuse it rather than create a duplicate.
INSERT INTO public.payments (
  business_id, date, amount, type, method, description, reference, status,
  allocation_status, provider, currency, provider_reference, payment_type, payment_method
) VALUES (
  'f2000000-0000-0000-0000-000000000002', CURRENT_DATE, 100, 'income', 'online',
  'Legacy pre-existing Paddle payment', 'ATOMIC-PADDLE-001', 'successful',
  'unallocated', 'paddle', 'USD', 'ATOMIC-PADDLE-001', 'receive', 'online'
);

INSERT INTO public.payment_webhook_events (provider, event_id, event_type, payload) VALUES
  ('paystack', 'atomic-test:paystack:001', 'transaction.completed', '{}'::jsonb),
  ('paddle', 'atomic-test:paddle:001', 'transaction.completed', '{}'::jsonb),
  ('paystack', 'atomic-test:underpayment:001', 'transaction.completed', '{}'::jsonb),
  ('paystack', 'atomic-test:invoice:001', 'transaction.completed', '{}'::jsonb);
 
INSERT INTO public.payment_webhook_events (provider, event_id, event_type, payload)
VALUES ('paystack', 'atomic-test:paystack:older:001', 'transaction.completed', '{}'::jsonb);

SELECT set_config('request.jwt.claims', '{"sub":"f4000000-0000-0000-0000-000000000001","role":"service_role"}', true);
SET LOCAL ROLE service_role;

DO $settle$
DECLARE
  v_result jsonb;
  v_rejected boolean := false;
  v_invalid_args_rejected boolean := false;
BEGIN
  -- NULL metadata and NULL provider must fail before any ledger/event lookup.
  BEGIN
    PERFORM public.settle_provider_payment(
      'paystack', 'ATOMIC-PAYSTACK-001', 'atomic-test:paystack:001',
      now(), 10000, 10000, 'NGN', NULL::jsonb
    );
    RAISE EXCEPTION 'NULL provider metadata was accepted';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    v_invalid_args_rejected := true;
  END;
  IF NOT v_invalid_args_rejected THEN
    RAISE EXCEPTION 'NULL provider metadata was not rejected with invalid-argument SQLSTATE';
  END IF;

  v_invalid_args_rejected := false;
  BEGIN
    PERFORM public.settle_provider_payment(
      NULL::text, 'ATOMIC-PAYSTACK-001', 'atomic-test:paystack:001',
      now(), 10000, 10000, 'NGN', '{}'::jsonb
    );
    RAISE EXCEPTION 'NULL provider was accepted';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    v_invalid_args_rejected := true;
  END;
  IF NOT v_invalid_args_rejected THEN
    RAISE EXCEPTION 'NULL provider was not rejected with invalid-argument SQLSTATE';
  END IF;

  v_result := public.settle_provider_payment(
    'paystack', 'ATOMIC-PAYSTACK-001', 'atomic-test:paystack:001',
    now(), 10500, 10000, 'NGN',
    jsonb_build_object('business_id','f2000000-0000-0000-0000-000000000001','plan_code','team','source','ci_runtime_test')
  );
  IF v_result->>'status' <> 'processed' THEN
    RAISE EXCEPTION 'Paystack settlement did not process: %', v_result;
  END IF;

  v_result := public.settle_provider_payment(
    'paystack', 'ATOMIC-PAYSTACK-001', 'atomic-test:paystack:001',
    now(), 10000, 10000, 'NGN',
    jsonb_build_object('business_id','f2000000-0000-0000-0000-000000000001','plan_code','team','source','ci_duplicate_test')
  );
  IF v_result->>'status' <> 'already_settled' THEN
    RAISE EXCEPTION 'Duplicate Paystack event was not idempotent: %', v_result;
  END IF;

  v_result := public.settle_provider_payment(
    'paystack', 'ATOMIC-PAYSTACK-OLDER-001', 'atomic-test:paystack:older:001',
    now() - interval '2 days', 5000, 5000, 'NGN',
    jsonb_build_object('business_id','f2000000-0000-0000-0000-000000000001','plan_code','starter','source','ci_delayed_old_payment')
  );
  IF v_result->>'status' <> 'processed' THEN
    RAISE EXCEPTION 'Delayed older Paystack payment was not recorded: %', v_result;
  END IF;

  v_result := public.settle_provider_payment(
    'paddle', 'ATOMIC-PADDLE-001', 'atomic-test:paddle:001',
    now(), 10500, 10000, 'USD',
    jsonb_build_object('business_id','f2000000-0000-0000-0000-000000000002','plan_code','starter','paddle_transaction_id','ATOMIC-PADDLE-001','paddle_subscription_id','sub_atomic_paddle_001','provider_customer_code','ctm_atomic_paddle_001','source','ci_runtime_test')
  );
  IF v_result->>'status' <> 'processed' THEN
    RAISE EXCEPTION 'Paddle settlement did not process: %', v_result;
  END IF;

  BEGIN
    PERFORM public.settle_provider_payment(
      'paystack', 'ATOMIC-UNDERPAYMENT-001', 'atomic-test:underpayment:001',
      now(), 9999, 10000, 'NGN',
      jsonb_build_object('business_id','f2000000-0000-0000-0000-000000000002','plan_code','starter','source','ci_underpayment_test')
    );
    RAISE EXCEPTION 'Underpayment was accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN
    RAISE EXCEPTION 'Underpayment was not rejected';
  END IF;

  v_result := public.settle_provider_payment(
    'paystack', 'ATOMIC-INVOICE-001', 'atomic-test:invoice:001',
    now(), 10500, 10000, 'NGN',
    jsonb_build_object('business_id','f2000000-0000-0000-0000-000000000001','source','ci_invoice_test')
  );
  IF v_result->>'status' <> 'processed' THEN
    RAISE EXCEPTION 'Invoice settlement did not process: %', v_result;
  END IF;
END;
$settle$;

RESET ROLE;
SELECT set_config('request.jwt.claims', '', true);

DO $assert$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.payment_transactions
    WHERE provider = 'paystack' AND provider_reference = 'ATOMIC-PAYSTACK-001'
      AND status = 'success' AND amount_cents = 10000 AND (metadata->>'provider_settled_amount_cents')::integer = 10500
  ) THEN RAISE EXCEPTION 'Paystack canonical ledger row was not settled'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.business_subscriptions
    WHERE business_id = 'f2000000-0000-0000-0000-000000000001'
      AND provider = 'paystack' AND plan_code = 'team' AND status = 'active'
  ) THEN RAISE EXCEPTION 'Paystack subscription was not activated'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.business_subscriptions
    WHERE business_id = 'f2000000-0000-0000-0000-000000000001'
      AND provider = 'paystack' AND plan_code = 'team'
  ) THEN RAISE EXCEPTION 'Delayed older payment rolled the active subscription back'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.payment_transactions
    WHERE provider_reference = 'ATOMIC-PAYSTACK-OLDER-001' AND status = 'success'
  ) THEN RAISE EXCEPTION 'Delayed older payment was not recorded in the canonical ledger'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.payment_webhook_events
    WHERE provider = 'paystack' AND event_id = 'atomic-test:paystack:001'
      AND processing_result = 'processed' AND processed_at IS NOT NULL
  ) THEN RAISE EXCEPTION 'Paystack event was not marked processed'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.business_entitlements
    WHERE business_id = 'f2000000-0000-0000-0000-000000000001' AND plan = 'team'
  ) THEN RAISE EXCEPTION 'Paystack entitlement was not synchronized'; END IF;

  IF (SELECT count(*) FROM public.subscription_payments WHERE provider_payment_id = 'ATOMIC-PAYSTACK-001') <> 1 THEN
    RAISE EXCEPTION 'Paystack subscription receipt was duplicated or missing';
  END IF;
  IF (SELECT amount_cents FROM public.subscription_payments WHERE provider_payment_id = 'ATOMIC-PAYSTACK-001') IS DISTINCT FROM 10000 THEN
    RAISE EXCEPTION 'Paystack subscription receipt did not use the canonical expected amount';
  END IF;

  IF (SELECT count(*) FROM public.payments WHERE provider_reference = 'ATOMIC-PAYSTACK-001') <> 1 THEN
    RAISE EXCEPTION 'Paystack accounting payment was duplicated or missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.payments
    WHERE provider_reference = 'ATOMIC-PAYSTACK-001' AND type = 'income' AND payment_type = 'receive'
  ) THEN RAISE EXCEPTION 'Accounting payment did not use the canonical income/receive aliases'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.payments
    WHERE provider_reference = 'ATOMIC-PAYSTACK-001' AND method = 'online' AND payment_method = 'online'
  ) THEN RAISE EXCEPTION 'Provider payment did not use the canonical online payment method'; END IF;
  IF (SELECT amount FROM public.payments WHERE provider_reference = 'ATOMIC-PAYSTACK-001') IS DISTINCT FROM 100::numeric THEN
    RAISE EXCEPTION 'Paystack accounting payment did not use the canonical expected amount';
  END IF;
  IF (SELECT status FROM public.payments WHERE provider_reference = 'ATOMIC-PAYSTACK-001') IS DISTINCT FROM 'successful' THEN
    RAISE EXCEPTION 'Paystack accounting payment used a non-canonical status';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.business_subscriptions
    WHERE business_id = 'f2000000-0000-0000-0000-000000000002'
      AND provider = 'paddle' AND plan_code = 'starter' AND status = 'active' AND amount_cents = 10000
      AND provider_subscription_id = 'sub_atomic_paddle_001'
      AND provider_customer_code = 'ctm_atomic_paddle_001'
  ) THEN RAISE EXCEPTION 'Paddle subscription/provider/customer/subscription identity/settled amount was not recorded'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.payment_transactions
    WHERE provider_reference = 'ATOMIC-PADDLE-001' AND amount_cents = 10000
      AND metadata->>'provider_settled_amount_cents' = '10500'
  ) THEN RAISE EXCEPTION 'Paddle ledger did not preserve expected and actual amounts separately'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.payment_webhook_events
    WHERE provider = 'paddle' AND event_id = 'atomic-test:paddle:001'
      AND processing_result = 'processed' AND processed_at IS NOT NULL
  ) THEN RAISE EXCEPTION 'Paddle webhook event was not marked processed'; END IF;

  IF (SELECT amount_cents FROM public.subscription_payments WHERE provider_payment_id = 'ATOMIC-PADDLE-001') IS DISTINCT FROM 10000 THEN
    RAISE EXCEPTION 'Paddle subscription receipt did not use the canonical expected amount';
  END IF;
  IF (SELECT amount FROM public.payments WHERE provider_reference = 'ATOMIC-PADDLE-001') IS DISTINCT FROM 100 THEN
    RAISE EXCEPTION 'Paddle accounting payment did not use the canonical expected amount';
  END IF;
  IF (SELECT count(*) FROM public.subscription_payments WHERE provider_payment_id = 'ATOMIC-PADDLE-001') <> 1 THEN
    RAISE EXCEPTION 'Paddle subscription receipt was duplicated or missing';
  END IF;
  IF (SELECT count(*) FROM public.payments WHERE provider_reference = 'ATOMIC-PADDLE-001') <> 1 THEN
    RAISE EXCEPTION 'Paddle accounting payment was duplicated or missing';
  END IF;

  IF (SELECT status FROM public.payment_transactions WHERE provider_reference = 'ATOMIC-UNDERPAYMENT-001') IS DISTINCT FROM 'processing' THEN
    RAISE EXCEPTION 'Rejected underpayment changed the payment ledger state';
  END IF;
  IF EXISTS (SELECT 1 FROM public.payments WHERE provider_reference = 'ATOMIC-UNDERPAYMENT-001') THEN
    RAISE EXCEPTION 'Rejected underpayment created an accounting payment';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.invoices
    WHERE id = 'f3000000-0000-0000-0000-000000000001'
      AND amount_paid = 100 AND balance = 0 AND status = 'paid'
  ) THEN RAISE EXCEPTION 'Invoice amount_paid/balance/status were not settled atomically'; END IF;
  IF (SELECT amount FROM public.payments WHERE provider_reference = 'ATOMIC-INVOICE-001') IS DISTINCT FROM 100::numeric THEN
    RAISE EXCEPTION 'Invoice accounting payment did not use the expected amount rather than provider gross';
  END IF;
  IF (SELECT (metadata->>'provider_settled_amount_cents')::integer FROM public.payment_transactions WHERE provider_reference = 'ATOMIC-INVOICE-001') IS DISTINCT FROM 10500 THEN
    RAISE EXCEPTION 'Invoice ledger did not preserve provider gross amount separately';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.payment_webhook_events
    WHERE provider = 'paystack' AND event_id = 'atomic-test:invoice:001'
      AND processing_result = 'processed' AND processed_at IS NOT NULL
  ) THEN RAISE EXCEPTION 'Invoice provider event was not marked processed'; END IF;

  IF (SELECT count(*) FROM public.payments WHERE provider_reference = 'ATOMIC-INVOICE-001' AND invoice_id = 'f3000000-0000-0000-0000-000000000001') <> 1 THEN
    RAISE EXCEPTION 'Invoice accounting payment was duplicated, missing, or unlinked';
  END IF;
END;
$assert$;

SELECT 'PASS: Paystack/Paddle atomic settlement, idempotency, underpayment rejection, invoice settlement and entitlement sync' AS result;

ROLLBACK;
