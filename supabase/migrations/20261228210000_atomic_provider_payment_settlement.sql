-- Atomic provider settlement boundary for Paystack and Paddle.
-- Provider verification remains in the edge functions; all financial side effects
-- happen in this single PostgreSQL transaction, serialized by the ledger row lock.

ALTER TABLE public.business_subscriptions
  DROP CONSTRAINT IF EXISTS business_subscriptions_provider_check;
ALTER TABLE public.business_subscriptions
  ADD CONSTRAINT business_subscriptions_provider_check
  CHECK (provider IN ('paystack','flutterwave','stripe','manual','paddle'));

-- The payments ledger also has a provider CHECK. Paddle must be admitted here
-- before the atomic RPC can write its accounting row.
ALTER TABLE public.payments
  DROP CONSTRAINT IF EXISTS payments_provider_check;
ALTER TABLE public.payments
  ADD CONSTRAINT payments_provider_check
  CHECK (provider IS NULL OR provider IN ('paystack','flutterwave','stripe','cash','bank_transfer','other','paddle'));

CREATE OR REPLACE FUNCTION public.settle_provider_payment(
  p_provider text,
  p_provider_reference text,
  p_event_id text,
  p_paid_at timestamptz,
  p_amount_cents integer,
  p_expected_amount_cents integer,
  p_currency text,
  p_provider_metadata jsonb DEFAULT '{}'::jsonb
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_tx public.payment_transactions%ROWTYPE;
  v_sub public.business_subscriptions%ROWTYPE;
  v_subscription_id uuid;
  v_invoice_id uuid;
  v_invoice public.invoices%ROWTYPE;
  v_paid numeric(12,2);
  v_balance numeric(12,2);
  v_next_billing timestamptz;
  v_plan_name text;
  v_cycle text;
  v_metadata jsonb;
BEGIN
  IF p_provider IS NULL OR p_provider NOT IN ('paystack','paddle')
     OR NULLIF(btrim(p_provider_reference),'') IS NULL
     OR NULLIF(btrim(p_event_id),'') IS NULL
     OR p_paid_at IS NULL
     OR p_amount_cents IS NULL OR p_amount_cents <= 0
     OR p_expected_amount_cents IS NULL OR p_expected_amount_cents <= 0
     OR NULLIF(btrim(p_currency),'') IS NULL
     OR p_provider_metadata IS NULL
     OR jsonb_typeof(p_provider_metadata) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Invalid provider settlement arguments' USING ERRCODE='22023';
  END IF;

  PERFORM 1 FROM public.payment_webhook_events
  WHERE provider = p_provider AND event_id = p_event_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Provider webhook event row not found' USING ERRCODE='P0002';
  END IF;

  SELECT * INTO v_tx
  FROM public.payment_transactions
  WHERE provider = p_provider AND provider_reference = p_provider_reference
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Payment ledger row not found' USING ERRCODE='P0002';
  END IF;

  IF v_tx.status = 'success' THEN
    UPDATE public.payment_webhook_events
      SET processed_at = now(), processing_result = 'processed', error = NULL
      WHERE provider = p_provider AND event_id = p_event_id;
    RETURN jsonb_build_object('status','already_settled','payment_id',v_tx.id);
  END IF;

  IF v_tx.status NOT IN ('pending','processing') THEN
    RAISE EXCEPTION 'Payment is not settleable from state %', v_tx.status USING ERRCODE='23514';
  END IF;

  IF v_tx.amount_cents IS DISTINCT FROM p_expected_amount_cents
     OR upper(v_tx.currency) IS DISTINCT FROM upper(p_currency) THEN
    RAISE EXCEPTION 'Provider amount or currency does not match ledger' USING ERRCODE='23514';
  END IF;

  IF p_amount_cents < p_expected_amount_cents THEN
    RAISE EXCEPTION 'Provider settlement is below the expected ledger amount' USING ERRCODE='23514';
  END IF;

  IF NOT (p_provider_metadata ? 'business_id')
     OR NULLIF(btrim(p_provider_metadata->>'business_id'),'') IS NULL
     OR (p_provider_metadata->>'business_id')::uuid IS DISTINCT FROM v_tx.business_id THEN
    RAISE EXCEPTION 'Provider metadata business does not match payment ledger' USING ERRCODE='23514';
  END IF;

  IF v_tx.kind IN ('subscription_checkout','subscription') AND (
       NOT (p_provider_metadata ? 'plan_code')
       OR NULLIF(btrim(p_provider_metadata->>'plan_code'),'') IS DISTINCT FROM v_tx.plan_code
     ) THEN
    RAISE EXCEPTION 'Provider metadata plan does not match subscription ledger' USING ERRCODE='23514';
  END IF;

  IF p_provider = 'paddle' AND (
       NULLIF(btrim(p_provider_metadata->>'paddle_transaction_id'),'') IS DISTINCT FROM p_provider_reference
       OR NULLIF(btrim(p_provider_metadata->>'paddle_subscription_id'),'') IS NULL
       OR NULLIF(btrim(p_provider_metadata->>'provider_customer_code'),'') IS NULL
     ) THEN
    RAISE EXCEPTION 'Paddle settlement requires matching transaction, subscription and customer identities' USING ERRCODE='23514';
  END IF;

  v_metadata := coalesce(v_tx.metadata,'{}'::jsonb) || coalesce(p_provider_metadata,'{}'::jsonb);
  UPDATE public.payment_transactions
  SET status = 'success',
      verified_at = now(),
      paid_at = p_paid_at,
      metadata = v_metadata || jsonb_build_object('provider_expected_amount_cents',p_expected_amount_cents,'provider_settled_amount_cents',p_amount_cents),
      updated_at = now()
  WHERE id = v_tx.id;

  IF v_tx.kind IN ('subscription','subscription_checkout') THEN
    v_cycle := CASE WHEN v_tx.billing_cycle = 'yearly' THEN 'yearly' ELSE 'monthly' END;
    v_plan_name := CASE v_tx.plan_code
      WHEN 'starter' THEN 'Starter' WHEN 'team' THEN 'Team'
      WHEN 'business' THEN 'Business' WHEN 'pro' THEN 'Pro'
      WHEN 'scale' THEN 'Scale' ELSE coalesce(v_tx.plan_code,'Starter') END;
    v_next_billing := NULLIF(p_provider_metadata->>'next_billing_date','')::timestamptz;
    IF v_next_billing IS NULL THEN
      v_next_billing := CASE WHEN v_cycle = 'yearly'
        THEN p_paid_at + interval '1 year'
        ELSE p_paid_at + interval '1 month' END;
    END IF;

    INSERT INTO public.business_subscriptions AS current_subscription (
      business_id, provider, provider_customer_code, provider_subscription_id, plan_code, plan_name,
      status, billing_cycle, amount_cents, currency, start_date,
      next_billing_date, cancel_at_period_end, cancelled_at,
      last_payment_reference, updated_at
    ) VALUES (
      v_tx.business_id, p_provider,
      NULLIF(p_provider_metadata->>'provider_customer_code',''),
      coalesce(NULLIF(p_provider_metadata->>'provider_subscription_id',''), NULLIF(p_provider_metadata->>'paddle_subscription_id','')),
      coalesce(v_tx.plan_code,'starter'), v_plan_name,
      'active', v_cycle, p_expected_amount_cents, v_tx.currency, p_paid_at,
      v_next_billing, false, null, p_provider_reference, now()
    )
    ON CONFLICT (business_id) DO UPDATE SET
      provider = excluded.provider,
      provider_customer_code = coalesce(excluded.provider_customer_code, current_subscription.provider_customer_code),
      provider_subscription_id = coalesce(excluded.provider_subscription_id, current_subscription.provider_subscription_id),
      plan_code = excluded.plan_code,
      plan_name = excluded.plan_name,
      status = 'active',
      billing_cycle = excluded.billing_cycle,
      amount_cents = excluded.amount_cents,
      currency = excluded.currency,
      start_date = excluded.start_date,
      next_billing_date = excluded.next_billing_date,
      cancel_at_period_end = false,
      cancelled_at = null,
      last_payment_reference = excluded.last_payment_reference,
      updated_at = now()
    WHERE current_subscription.start_date IS NULL
       OR excluded.start_date >= current_subscription.start_date
    RETURNING id INTO v_subscription_id;

    -- A delayed webhook for an older, still-pending payment must be recorded
    -- without rolling the current subscription or entitlement back to an
    -- earlier plan. Keep the current subscription identity for the response.
    IF v_subscription_id IS NULL THEN
      SELECT id INTO v_subscription_id
      FROM public.business_subscriptions
      WHERE business_id = v_tx.business_id;
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM public.subscription_payments
      WHERE provider = p_provider AND provider_payment_id = p_provider_reference
    ) THEN
      INSERT INTO public.subscription_payments (
        business_id, subscription_id, provider, provider_payment_id,
        amount_cents, currency, status, description, paid_at
      ) VALUES (
        v_tx.business_id, v_subscription_id, p_provider, p_provider_reference,
        p_expected_amount_cents, v_tx.currency, 'successful',
        v_plan_name || ' plan (' || v_cycle || ')', p_paid_at
      );
    END IF;
  ELSE
    v_invoice_id := NULLIF(v_tx.metadata->>'invoice_id','')::uuid;
    IF v_tx.kind = 'invoice' AND v_invoice_id IS NULL THEN
      RAISE EXCEPTION 'Invoice payment is missing its invoice identifier' USING ERRCODE='23514';
    END IF;
    IF v_invoice_id IS NOT NULL THEN
      SELECT * INTO v_invoice FROM public.invoices
      WHERE id = v_invoice_id AND business_id = v_tx.business_id
      FOR UPDATE;
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice does not belong to payment business or does not exist' USING ERRCODE='23503';
      END IF;
      IF (p_expected_amount_cents::numeric / 100) > greatest(coalesce(v_invoice.total,0) - coalesce(v_invoice.amount_paid,0),0) + 0.01 THEN
        RAISE EXCEPTION 'Provider payment exceeds the outstanding invoice balance' USING ERRCODE='23514';
      END IF;
      v_paid := coalesce(v_invoice.amount_paid,0) + (p_expected_amount_cents::numeric / 100);
      v_balance := greatest(0, coalesce(v_invoice.total,0) - v_paid);
      UPDATE public.invoices
      SET amount_paid = v_paid,
          balance = v_balance,
          status = CASE WHEN v_balance <= 0.01 THEN 'paid' ELSE 'partially_paid' END,
          updated_at = now()
      WHERE id = v_invoice_id AND business_id = v_tx.business_id;
    END IF;
  END IF;

  -- The payment ledger row is locked above, so this check is serialized for
  -- this provider reference. Also recognize legacy accounting rows created
  -- before the atomic settlement RPC was introduced.
  IF NOT EXISTS (
    SELECT 1 FROM public.payments
    WHERE business_id = v_tx.business_id
      AND (provider = p_provider OR provider IS NULL)
      AND (provider_reference = p_provider_reference OR reference = p_provider_reference)
  ) THEN
    INSERT INTO public.payments (
      business_id, date, amount, type, method, description, reference,
      status, allocation_status, invoice_id, provider, currency,
      provider_reference, payment_type, payment_method
    ) VALUES (
      v_tx.business_id, p_paid_at::date, p_expected_amount_cents::numeric / 100,
      'income', 'online',
      CASE WHEN v_invoice_id IS NOT NULL THEN initcap(p_provider) || ' invoice payment'
           ELSE initcap(p_provider) || ' subscription payment' END,
      p_provider_reference, 'successful', 'unallocated', v_invoice_id,
      p_provider, v_tx.currency, p_provider_reference,
      'receive', 'online'
    );
  END IF;

  UPDATE public.payment_webhook_events
  SET processed_at = now(), processing_result = 'processed', error = NULL
  WHERE provider = p_provider AND event_id = p_event_id;

  RETURN jsonb_build_object(
    'status','processed',
    'payment_id',v_tx.id,
    'business_id',v_tx.business_id,
    'subscription_id',v_subscription_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.settle_provider_payment(text,text,text,timestamptz,integer,integer,text,jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.settle_provider_payment(text,text,text,timestamptz,integer,integer,text,jsonb) TO service_role;
COMMENT ON FUNCTION public.settle_provider_payment(text,text,text,timestamptz,integer,integer,text,jsonb) IS
  'Atomic, idempotent provider settlement. Locks the canonical payment ledger row and commits payment state, subscription/entitlement trigger, receipt history, invoice balance, accounting payment, and webhook event outcome in one transaction.';
