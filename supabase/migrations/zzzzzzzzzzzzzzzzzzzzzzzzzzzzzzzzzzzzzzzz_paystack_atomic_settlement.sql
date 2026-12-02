-- Atomic, idempotent Paystack settlement shared by webhook, browser return,
-- and reconciliation callers. Provider verification remains in trusted edge
-- functions; this SECURITY DEFINER RPC is callable only with service_role.
--
-- Legacy success rows are NOT replayed automatically: the old handlers could
-- commit ledger success before downstream invoice/accounting writes. Their
-- side-effect completion is unknowable, so they are quarantined for explicit
-- reconciliation instead of risking a duplicate financial credit.

BEGIN;

ALTER TABLE public.payment_transactions
  ADD COLUMN IF NOT EXISTS settlement_state TEXT NOT NULL DEFAULT 'pending',
  ADD COLUMN IF NOT EXISTS settlement_completed_at TIMESTAMPTZ;

DO $constraint$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.payment_transactions'::regclass
      AND conname = 'payment_transactions_settlement_state_check'
  ) THEN
    ALTER TABLE public.payment_transactions
      ADD CONSTRAINT payment_transactions_settlement_state_check
      CHECK (settlement_state IN ('pending', 'completed', 'needs_reconciliation'));
  END IF;
END;
$constraint$;

-- A success recorded by the old split handlers may or may not have completed
-- downstream side effects. Do not guess; require a controlled reconciliation.
UPDATE public.payment_transactions
SET settlement_state = 'needs_reconciliation'
WHERE status = 'success'
  AND settlement_state = 'pending';

-- The original invoice CHECK omitted partially_paid even though the product and
-- payment flows persist that state. Make the persisted state vocabulary match
-- the actual accounts-receivable lifecycle.
ALTER TABLE public.invoices DROP CONSTRAINT IF EXISTS invoices_status_check;
ALTER TABLE public.invoices
  ADD CONSTRAINT invoices_status_check
  CHECK (status IN ('draft', 'sent', 'partially_paid', 'paid', 'overdue', 'cancelled'))
  NOT VALID;
ALTER TABLE public.invoices VALIDATE CONSTRAINT invoices_status_check;

CREATE INDEX IF NOT EXISTS payment_transactions_settlement_state_idx
  ON public.payment_transactions (settlement_state, created_at);

-- The provider accounting receipt must have a real schema-level idempotency
-- constraint. The edge functions already write this key, but the canonical
-- migration chain did not create the column/index.
ALTER TABLE public.payments
  ADD COLUMN IF NOT EXISTS idempotency_key TEXT;

DO $duplicates$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.payments
    WHERE idempotency_key IS NOT NULL
    GROUP BY idempotency_key
    HAVING COUNT(*) > 1
  ) THEN
    RAISE EXCEPTION 'duplicate payments.idempotency_key values must be reconciled before unique index creation';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.subscription_payments
    WHERE provider_payment_id IS NOT NULL
    GROUP BY provider, provider_payment_id
    HAVING COUNT(*) > 1
  ) THEN
    RAISE EXCEPTION 'duplicate subscription_payments.provider_payment_id values must be reconciled before unique index creation';
  END IF;
END;
$duplicates$;

CREATE UNIQUE INDEX IF NOT EXISTS payments_idempotency_key_uidx
  ON public.payments (idempotency_key)
  WHERE idempotency_key IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS subscription_payments_provider_payment_id_uidx
  ON public.subscription_payments (provider, provider_payment_id)
  WHERE provider_payment_id IS NOT NULL;

CREATE OR REPLACE FUNCTION public.settle_paystack_payment(
  p_reference TEXT,
  p_requested_amount_cents BIGINT,
  p_provider_amount_cents BIGINT,
  p_currency TEXT,
  p_paid_at TIMESTAMPTZ DEFAULT NULL,
  p_provider_metadata JSONB DEFAULT '{}'::jsonb,
  p_source TEXT DEFAULT 'webhook'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_tx public.payment_transactions%ROWTYPE;
  v_invoice public.invoices%ROWTYPE;
  v_subscription public.business_subscriptions%ROWTYPE;
  v_subscription_payment public.subscription_payments%ROWTYPE;
  v_existing_accounting public.payments%ROWTYPE;
  v_invoice_id UUID;
  v_payment_id UUID;
  v_paid_at TIMESTAMPTZ := COALESCE(p_paid_at, NOW());
  v_amount NUMERIC(14,2);
  v_balance NUMERIC(14,2);
  v_new_paid NUMERIC(14,2);
  v_cycle TEXT;
  v_plan TEXT;
  v_plan_name TEXT;
  v_base_date TIMESTAMPTZ;
  v_next_billing TIMESTAMPTZ;
  v_base_amount_cents INTEGER;
BEGIN
  IF COALESCE(current_setting('request.jwt.claim.role', true), '') <> 'service_role'
     AND COALESCE(auth.role(), '') <> 'service_role' THEN
    RAISE EXCEPTION 'service_role required for Paystack settlement'
      USING ERRCODE = '42501';
  END IF;

  IF NULLIF(btrim(p_reference), '') IS NULL
     OR p_requested_amount_cents IS NULL
     OR p_provider_amount_cents IS NULL
     OR p_requested_amount_cents <= 0
     OR p_provider_amount_cents < p_requested_amount_cents
     OR NULLIF(btrim(p_currency), '') IS NULL
     OR COALESCE(p_source, '') NOT IN ('webhook', 'browser_return', 'reconciliation')
     OR jsonb_typeof(COALESCE(p_provider_metadata, '{}'::jsonb)) <> 'object' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_SETTLEMENT_INPUT');
  END IF;

  SELECT * INTO v_tx
  FROM public.payment_transactions
  WHERE provider = 'paystack'
    AND provider_reference = btrim(p_reference)
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_REFERENCE_NOT_FOUND');
  END IF;

  -- A completed retry must still match the immutable ledger amount/currency.
  -- Otherwise a caller could receive a false idempotent success for a different
  -- amount or currency. Never downgrade an already-completed settlement.
  IF v_tx.settlement_state = 'completed' THEN
    IF v_tx.status IS DISTINCT FROM 'success' THEN
      RETURN jsonb_build_object(
        'ok', false, 'error', 'SETTLEMENT_STATE_INCONSISTENT',
        'payment_transaction_id', v_tx.id
      );
    END IF;
    IF v_tx.amount_cents IS NULL
       OR p_requested_amount_cents <> v_tx.amount_cents::BIGINT
       OR p_provider_amount_cents < v_tx.amount_cents::BIGINT
       OR upper(btrim(p_currency)) IS DISTINCT FROM upper(btrim(v_tx.currency)) THEN
      RETURN jsonb_build_object(
        'ok', false, 'error', 'AMOUNT_OR_CURRENCY_MISMATCH',
        'payment_transaction_id', v_tx.id
      );
    END IF;
    RETURN jsonb_build_object(
      'ok', true, 'idempotent', true, 'status', 'completed',
      'payment_transaction_id', v_tx.id
    );
  END IF;

  -- A pre-existing success from the former split-write handlers is ambiguous.
  -- It must never be replayed automatically.
  IF v_tx.status = 'success'
     AND v_tx.settlement_state = 'needs_reconciliation' THEN
    RETURN jsonb_build_object(
      'ok', false, 'error', 'MANUAL_RECONCILIATION_REQUIRED',
      'payment_transaction_id', v_tx.id
    );
  END IF;
  IF v_tx.status = 'success'
     AND v_tx.settlement_state = 'pending' THEN
    UPDATE public.payment_transactions
    SET settlement_state = 'needs_reconciliation'
    WHERE id = v_tx.id;
    RETURN jsonb_build_object(
      'ok', false, 'error', 'MANUAL_RECONCILIATION_REQUIRED',
      'payment_transaction_id', v_tx.id
    );
  END IF;
  IF v_tx.status NOT IN ('pending', 'processing') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_NOT_SETTLEABLE');
  END IF;

  IF v_tx.amount_cents IS NULL
     OR p_requested_amount_cents <> v_tx.amount_cents::BIGINT
     OR p_provider_amount_cents < v_tx.amount_cents::BIGINT
     OR upper(btrim(p_currency)) IS DISTINCT FROM upper(btrim(v_tx.currency)) THEN
    UPDATE public.payment_transactions
    SET status = 'failed',
        metadata = COALESCE(metadata, '{}'::jsonb) ||
          jsonb_build_object(
            'settlement_error', 'amount_or_currency_mismatch',
            'settlement_source', p_source,
            'provider_amount_cents', p_provider_amount_cents,
            'requested_amount_cents', p_requested_amount_cents,
            'provider_currency', p_currency
          )
    WHERE id = v_tx.id;
    RETURN jsonb_build_object('ok', false, 'error', 'AMOUNT_OR_CURRENCY_MISMATCH');
  END IF;

  v_amount := round(v_tx.amount_cents::numeric / 100, 2);

  IF v_tx.kind IN ('subscription', 'subscription_checkout') THEN
    v_cycle := CASE WHEN v_tx.billing_cycle = 'yearly' THEN 'yearly' ELSE 'monthly' END;
    v_plan := COALESCE(NULLIF(v_tx.plan_code, ''), 'starter');
    v_plan_name := CASE v_plan
      WHEN 'starter' THEN 'Starter'
      WHEN 'team' THEN 'Team'
      WHEN 'business' THEN 'Business'
      WHEN 'pro' THEN 'Pro'
      WHEN 'scale' THEN 'Scale'
      ELSE v_plan
    END;

    SELECT * INTO v_subscription
    FROM public.business_subscriptions
    WHERE business_id = v_tx.business_id
    FOR UPDATE;

    v_base_date := GREATEST(
      COALESCE(v_subscription.next_billing_date, v_paid_at),
      v_paid_at
    );
    v_next_billing := CASE
      WHEN v_cycle = 'yearly' THEN v_base_date + INTERVAL '1 year'
      ELSE v_base_date + INTERVAL '1 month'
    END;

    v_base_amount_cents := CASE
      WHEN COALESCE(v_tx.metadata->>'base_amount_cents', '') ~ '^[0-9]+$'
        THEN (v_tx.metadata->>'base_amount_cents')::INTEGER
      ELSE v_tx.amount_cents
    END;

    INSERT INTO public.business_subscriptions (
      business_id, provider, plan_code, plan_name, status, billing_cycle,
      amount_cents, currency, start_date, next_billing_date,
      cancel_at_period_end, cancelled_at, last_payment_reference, updated_at
    ) VALUES (
      v_tx.business_id, 'paystack', v_plan, v_plan_name, 'active', v_cycle,
      v_base_amount_cents, v_tx.currency,
      COALESCE(v_subscription.start_date, v_paid_at), v_next_billing,
      false, NULL, v_tx.provider_reference, NOW()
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
      cancel_at_period_end = false,
      cancelled_at = NULL,
      last_payment_reference = EXCLUDED.last_payment_reference,
      updated_at = NOW()
    RETURNING * INTO v_subscription;

    SELECT * INTO v_subscription_payment
    FROM public.subscription_payments
    WHERE provider = 'paystack'
      AND provider_payment_id = v_tx.provider_reference
    FOR UPDATE;

    IF FOUND THEN
      IF v_subscription_payment.business_id IS DISTINCT FROM v_tx.business_id
         OR v_subscription_payment.amount_cents IS DISTINCT FROM v_tx.amount_cents
         OR upper(v_subscription_payment.currency) IS DISTINCT FROM upper(v_tx.currency) THEN
        RAISE EXCEPTION 'subscription payment reference is already bound to different settlement data';
      END IF;
    ELSE
      INSERT INTO public.subscription_payments (
        business_id, subscription_id, provider, provider_payment_id,
        amount_cents, currency, status, description, paid_at
      ) VALUES (
        v_tx.business_id, v_subscription.id, 'paystack', v_tx.provider_reference,
        v_tx.amount_cents, v_tx.currency, 'successful',
        v_plan_name || ' plan (' || v_cycle || ')', v_paid_at
      );
    END IF;
  ELSE
    v_invoice_id := NULLIF(v_tx.metadata->>'invoice_id', '')::UUID;
    IF v_invoice_id IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'INVOICE_REFERENCE_MISSING');
    END IF;

    SELECT * INTO v_invoice
    FROM public.invoices
    WHERE id = v_invoice_id
      AND business_id = v_tx.business_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'error', 'INVOICE_NOT_FOUND');
    END IF;
    IF v_invoice.status IN ('cancelled', 'paid') THEN
      RETURN jsonb_build_object('ok', false, 'error', 'INVOICE_NOT_PAYABLE');
    END IF;

    v_balance := GREATEST(
      COALESCE(v_invoice.total, 0) - COALESCE(v_invoice.amount_paid, 0),
      0
    );
    IF v_amount > v_balance THEN
      RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_EXCEEDS_INVOICE_BALANCE');
    END IF;
  END IF;

  -- Existing provider accounting receipt means the old side effect was already
  -- applied. New writes use a unique idempotency key, so a retry cannot insert
  -- another receipt or increment the invoice twice.
  SELECT * INTO v_existing_accounting
  FROM public.payments
  WHERE business_id = v_tx.business_id
    AND provider = 'paystack'
    AND (provider_reference = v_tx.provider_reference OR reference = v_tx.provider_reference)
  ORDER BY created_at, id
  LIMIT 1
  FOR UPDATE;

  IF NOT FOUND THEN
    INSERT INTO public.payments (
      business_id, date, amount, type, method, description, reference,
      status, allocation_status, invoice_id, provider, currency,
      provider_reference, payment_type, payment_method, idempotency_key
    ) VALUES (
      v_tx.business_id, v_paid_at::date, v_amount, 'income', 'paystack',
      CASE WHEN v_tx.kind IN ('subscription', 'subscription_checkout')
        THEN 'Paystack subscription payment'
        ELSE 'Paystack invoice payment'
      END,
      v_tx.provider_reference, 'completed',
      CASE WHEN v_invoice_id IS NULL THEN 'unallocated' ELSE 'allocated' END,
      v_invoice_id, 'paystack', v_tx.currency, v_tx.provider_reference,
      'receive', 'paystack', 'paystack:' || v_tx.provider_reference
    )
    ON CONFLICT (idempotency_key)
      WHERE idempotency_key IS NOT NULL
      DO NOTHING
    RETURNING id INTO v_payment_id;

    IF v_payment_id IS NULL THEN
      SELECT id INTO v_payment_id
      FROM public.payments
      WHERE business_id = v_tx.business_id
        AND idempotency_key = 'paystack:' || v_tx.provider_reference;
      IF v_payment_id IS NULL THEN
        RAISE EXCEPTION 'idempotency key belongs to a different accounting row';
      END IF;
    END IF;

    IF v_tx.kind NOT IN ('subscription', 'subscription_checkout')
       AND v_payment_id IS NOT NULL THEN
      v_new_paid := COALESCE(v_invoice.amount_paid, 0) + v_amount;
      UPDATE public.invoices
      SET amount_paid = v_new_paid,
          balance = GREATEST(COALESCE(v_invoice.total, 0) - v_new_paid, 0),
          status = CASE
            WHEN GREATEST(COALESCE(v_invoice.total, 0) - v_new_paid, 0) <= 0
              THEN 'paid'
            ELSE 'partially_paid'
          END,
          updated_at = NOW()
      WHERE id = v_invoice_id
        AND business_id = v_tx.business_id;
    END IF;
  ELSE
    IF v_existing_accounting.amount IS DISTINCT FROM v_amount
       OR v_existing_accounting.invoice_id IS DISTINCT FROM v_invoice_id
       OR upper(COALESCE(v_existing_accounting.currency, '')) IS DISTINCT FROM upper(v_tx.currency)
       OR (v_existing_accounting.idempotency_key IS NOT NULL
           AND v_existing_accounting.idempotency_key IS DISTINCT FROM 'paystack:' || v_tx.provider_reference) THEN
      RAISE EXCEPTION 'accounting payment reference is already bound to different settlement data';
    END IF;
    v_payment_id := v_existing_accounting.id;
    UPDATE public.payments
    SET idempotency_key = COALESCE(idempotency_key, 'paystack:' || v_tx.provider_reference)
    WHERE id = v_existing_accounting.id
      AND idempotency_key IS NULL;
  END IF;

  -- The ledger becomes successful only in the same transaction as every
  -- downstream write. Any SQL error rolls the whole settlement back.
  UPDATE public.payment_transactions
  SET status = 'success',
      verified_at = COALESCE(verified_at, NOW()),
      paid_at = v_paid_at,
      settlement_state = 'completed',
      settlement_completed_at = NOW(),
      metadata = COALESCE(metadata, '{}'::jsonb) ||
        COALESCE(p_provider_metadata, '{}'::jsonb) ||
        jsonb_build_object(
          'paystack_status', 'success',
          'settlement_source', p_source,
          'provider_amount_cents', p_provider_amount_cents,
          'provider_currency', p_currency
        )
  WHERE id = v_tx.id;

  RETURN jsonb_build_object(
    'ok', true, 'idempotent', false, 'status', 'completed',
    'payment_transaction_id', v_tx.id, 'accounting_payment_id', v_payment_id
  );
END;
$$;

REVOKE ALL ON FUNCTION public.settle_paystack_payment(TEXT, BIGINT, BIGINT, TEXT, TIMESTAMPTZ, JSONB, TEXT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.settle_paystack_payment(TEXT, BIGINT, BIGINT, TEXT, TIMESTAMPTZ, JSONB, TEXT)
  TO service_role;

COMMENT ON FUNCTION public.settle_paystack_payment(TEXT, BIGINT, BIGINT, TEXT, TIMESTAMPTZ, JSONB, TEXT) IS
  'Single atomic Paystack settlement entrypoint. Service-role only; locks the ledger row, applies subscription/invoice/accounting side effects, and marks settlement complete in one transaction.';

COMMIT;
