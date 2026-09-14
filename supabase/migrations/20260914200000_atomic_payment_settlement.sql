-- Atomic, idempotent payment settlement boundary.
-- Provider verification happens in the Edge Function; this RPC makes the
-- ledger + subscription/invoice + accounting side effects one transaction.
-- It is also safe to call again after an Edge Function crash because the
-- ledger row and downstream payment reference are locked/deduplicated.

CREATE OR REPLACE FUNCTION public.settle_payment_transaction(
  p_ledger_id UUID,
  p_paid_at TIMESTAMPTZ DEFAULT NOW(),
  p_metadata JSONB DEFAULT '{}'::jsonb
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_ledger public.payment_transactions%ROWTYPE;
  v_subscription public.business_subscriptions%ROWTYPE;
  v_plan_name TEXT;
  v_cycle TEXT;
  v_next TIMESTAMPTZ;
  v_invoice_id UUID;
  v_invoice RECORD;
  v_existing_payment UUID;
  v_paid NUMERIC;
  v_balance NUMERIC;
BEGIN
  SELECT * INTO v_ledger
  FROM public.payment_transactions
  WHERE id = p_ledger_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'payment ledger row not found';
  END IF;

  IF v_ledger.status NOT IN ('pending', 'processing', 'success') THEN
    RAISE EXCEPTION 'payment is not settleable: %', v_ledger.status;
  END IF;

  IF v_ledger.status <> 'success' THEN
    UPDATE public.payment_transactions
    SET status = 'success',
        verified_at = COALESCE(verified_at, NOW()),
        paid_at = COALESCE(v_ledger.paid_at, p_paid_at),
        metadata = COALESCE(v_ledger.metadata, '{}'::jsonb) || COALESCE(p_metadata, '{}'::jsonb),
        updated_at = NOW()
    WHERE id = v_ledger.id;

    SELECT * INTO v_ledger
    FROM public.payment_transactions
    WHERE id = v_ledger.id;
  ELSE
    UPDATE public.payment_transactions
    SET metadata = COALESCE(v_ledger.metadata, '{}'::jsonb) || COALESCE(p_metadata, '{}'::jsonb),
        paid_at = COALESCE(v_ledger.paid_at, p_paid_at),
        updated_at = NOW()
    WHERE id = v_ledger.id;
    v_ledger.metadata := COALESCE(v_ledger.metadata, '{}'::jsonb) || COALESCE(p_metadata, '{}'::jsonb);
    v_ledger.paid_at := COALESCE(v_ledger.paid_at, p_paid_at);
  END IF;

  IF v_ledger.kind IN ('subscription', 'subscription_checkout') THEN
    v_plan_name := COALESCE(NULLIF(v_ledger.metadata->>'plan_name', ''), NULLIF(v_ledger.plan_code, ''), 'Subscription');
    v_cycle := CASE WHEN v_ledger.billing_cycle = 'yearly' THEN 'yearly' ELSE 'monthly' END;
    v_next := v_ledger.paid_at + CASE WHEN v_cycle = 'yearly' THEN INTERVAL '1 year' ELSE INTERVAL '1 month' END;

    INSERT INTO public.business_subscriptions (
      business_id, provider, plan_code, plan_name, status, billing_cycle,
      amount_cents, currency, start_date, next_billing_date,
      trial_ends_at, cancelled_at, last_payment_reference, updated_at
    ) VALUES (
      v_ledger.business_id, v_ledger.provider, COALESCE(v_ledger.plan_code, 'starter'),
      v_plan_name, 'active', v_cycle, v_ledger.amount_cents, v_ledger.currency,
      v_ledger.paid_at, v_next, NULL, NULL, v_ledger.provider_reference, NOW()
    )
    ON CONFLICT (business_id) DO UPDATE SET
      provider = EXCLUDED.provider,
      plan_code = EXCLUDED.plan_code,
      plan_name = EXCLUDED.plan_name,
      status = 'active',
      billing_cycle = EXCLUDED.billing_cycle,
      amount_cents = EXCLUDED.amount_cents,
      currency = EXCLUDED.currency,
      next_billing_date = EXCLUDED.next_billing_date,
      cancelled_at = NULL,
      last_payment_reference = EXCLUDED.last_payment_reference,
      updated_at = NOW();

    SELECT * INTO v_subscription
    FROM public.business_subscriptions
    WHERE business_id = v_ledger.business_id
    FOR UPDATE;

    SELECT id INTO v_existing_payment
    FROM public.subscription_payments
    WHERE provider_payment_id = v_ledger.provider_reference
    LIMIT 1
    FOR UPDATE;

    IF v_existing_payment IS NULL THEN
      INSERT INTO public.subscription_payments (
        business_id, subscription_id, provider, provider_payment_id,
        amount_cents, currency, status, description, paid_at
      ) VALUES (
        v_ledger.business_id, v_subscription.id, v_ledger.provider,
        v_ledger.provider_reference, v_ledger.amount_cents, v_ledger.currency,
        'successful', v_plan_name || ' plan (' || v_cycle || ')', v_ledger.paid_at
      );
    END IF;
  ELSE
    v_invoice_id := NULLIF(v_ledger.metadata->>'invoice_id', '')::UUID;

    SELECT id INTO v_existing_payment
    FROM public.payments
    WHERE business_id = v_ledger.business_id
      AND reference = v_ledger.provider_reference
    LIMIT 1
    FOR UPDATE;

    IF v_existing_payment IS NULL THEN
      IF v_invoice_id IS NOT NULL THEN
        SELECT id, total, amount_paid INTO v_invoice
        FROM public.invoices
        WHERE id = v_invoice_id AND business_id = v_ledger.business_id
        FOR UPDATE;

        IF FOUND THEN
          v_paid := COALESCE(v_invoice.amount_paid, 0) + (COALESCE(v_ledger.amount_cents, 0)::NUMERIC / 100);
          v_balance := GREATEST(0, COALESCE(v_invoice.total, 0) - v_paid);
          UPDATE public.invoices
          SET amount_paid = v_paid,
              balance = v_balance,
              status = CASE WHEN v_balance <= 0.01 THEN 'paid' ELSE 'partially_paid' END,
              updated_at = NOW()
          WHERE id = v_invoice_id AND business_id = v_ledger.business_id;
        END IF;
      END IF;

      INSERT INTO public.payments (
        business_id, date, amount, type, method, description, reference,
        status, allocation_status, invoice_id, provider, currency,
        provider_reference, payment_type, payment_method, idempotency_key
      ) VALUES (
        v_ledger.business_id, v_ledger.paid_at::DATE,
        COALESCE(v_ledger.amount_cents, 0)::NUMERIC / 100,
        'receive', v_ledger.provider, 'Paystack customer payment',
        v_ledger.provider_reference, 'completed',
        CASE WHEN v_invoice_id IS NULL THEN 'unallocated' ELSE 'allocated' END,
        v_invoice_id, v_ledger.provider, v_ledger.currency,
        v_ledger.provider_reference, v_ledger.kind, v_ledger.provider,
        'paystack:' || v_ledger.provider_reference
      );
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'ledger_id', v_ledger.id,
    'business_id', v_ledger.business_id,
    'status', 'success',
    'provider_reference', v_ledger.provider_reference
  );
END;
$$;

REVOKE ALL ON FUNCTION public.settle_payment_transaction(UUID,TIMESTAMPTZ,JSONB) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.settle_payment_transaction(UUID,TIMESTAMPTZ,JSONB) TO service_role;
