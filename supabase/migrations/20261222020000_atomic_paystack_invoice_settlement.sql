-- Atomic Paystack customer-invoice settlement.
-- All financial effects and the authoritative payment state commit or roll back together.
CREATE TABLE IF NOT EXISTS public.payment_settlement_effects (
  payment_transaction_id uuid PRIMARY KEY
    REFERENCES public.payment_transactions(id) ON DELETE RESTRICT,
  business_id uuid NOT NULL REFERENCES public.businesses(id) ON DELETE RESTRICT,
  invoice_id uuid NOT NULL REFERENCES public.invoices(id) ON DELETE RESTRICT,
  payment_id uuid NOT NULL UNIQUE REFERENCES public.payments(id) ON DELETE RESTRICT,
  amount numeric(14,2) NOT NULL CHECK (amount > 0),
  currency text NOT NULL,
  settled_at timestamptz NOT NULL
);

ALTER TABLE public.invoices
  ADD COLUMN IF NOT EXISTS paid_at timestamptz;

ALTER TABLE public.payment_settlement_effects ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.payment_settlement_effects FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.payment_settlement_effects TO service_role;

CREATE OR REPLACE FUNCTION public.settle_paystack_invoice_payment(
  p_reference text,
  p_paid_at timestamptz DEFAULT now(),
  p_provider_metadata jsonb DEFAULT '{}'::jsonb,
  p_event_id text DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_tx public.payment_transactions%ROWTYPE;
  v_invoice public.invoices%ROWTYPE;
  v_effect public.payment_settlement_effects%ROWTYPE;
  v_payment_id uuid;
  v_amount numeric(14,2);
  v_paid numeric(14,2);
  v_balance numeric(14,2);
  v_status text;
  v_paid_at timestamptz := COALESCE(p_paid_at, now());
BEGIN
  IF COALESCE(auth.role(), '') <> 'service_role' THEN
    RAISE EXCEPTION 'service role required' USING ERRCODE = '42501';
  END IF;
  IF NULLIF(btrim(p_reference), '') IS NULL THEN
    RAISE EXCEPTION 'payment reference is required' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_tx
  FROM public.payment_transactions
  WHERE provider = 'paystack' AND provider_reference = btrim(p_reference)
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'unknown Paystack payment reference' USING ERRCODE = 'P0002';
  END IF;

  IF v_tx.kind IN ('subscription', 'subscription_checkout') THEN
    RAISE EXCEPTION 'subscription payment cannot settle an invoice' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_effect
  FROM public.payment_settlement_effects
  WHERE payment_transaction_id = v_tx.id;
  IF FOUND THEN
    IF p_event_id IS NOT NULL THEN
      UPDATE public.payment_webhook_events
      SET processed_at = now(), processing_result = 'processed', error = NULL
      WHERE provider = 'paystack' AND event_id = p_event_id;
    END IF;
    SELECT amount_paid, balance, status INTO v_paid, v_balance, v_status
    FROM public.invoices WHERE id = v_effect.invoice_id AND business_id = v_effect.business_id;
    RETURN jsonb_build_object(
      'ok', true, 'idempotent', true, 'payment_id', v_effect.payment_id,
      'invoice_id', v_effect.invoice_id, 'amount_paid', v_paid,
      'balance', v_balance, 'status', v_status
    );
  END IF;

  -- A success written by the former multi-request flow may have partial side
  -- effects. Never guess whether amount_paid was already incremented.
  IF v_tx.status = 'success' THEN
    RAISE EXCEPTION 'legacy successful payment requires reconciliation before replay'
      USING ERRCODE = '55000';
  END IF;
  IF v_tx.status NOT IN ('pending', 'processing') THEN
    RAISE EXCEPTION 'payment is not eligible for settlement (status=%)', v_tx.status
      USING ERRCODE = '55000';
  END IF;

  IF v_tx.metadata IS NULL OR NULLIF(v_tx.metadata->>'invoice_id', '') IS NULL THEN
    RAISE EXCEPTION 'invoice payment is missing invoice_id metadata' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_invoice
  FROM public.invoices
  WHERE id = (v_tx.metadata->>'invoice_id')::uuid
    AND business_id = v_tx.business_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'invoice not found in payment business' USING ERRCODE = 'P0002';
  END IF;
  IF lower(COALESCE(v_invoice.status, '')) IN ('void', 'cancelled') THEN
    RAISE EXCEPTION 'void or cancelled invoice cannot receive payment' USING ERRCODE = '55000';
  END IF;
  IF NULLIF(v_invoice.currency, '') IS NOT NULL
     AND upper(v_invoice.currency) <> upper(v_tx.currency) THEN
    RAISE EXCEPTION 'invoice/payment currency mismatch' USING ERRCODE = '22023';
  END IF;

  IF v_tx.amount_cents IS NULL OR v_tx.amount_cents <= 0 THEN
    RAISE EXCEPTION 'payment amount must be positive' USING ERRCODE = '22023';
  END IF;
  v_amount := round(v_tx.amount_cents::numeric / 100, 2);
  IF v_amount <= 0 THEN
    RAISE EXCEPTION 'payment amount must be positive' USING ERRCODE = '22023';
  END IF;
  IF v_amount > GREATEST(COALESCE(v_invoice.total, 0) - COALESCE(v_invoice.amount_paid, 0), 0) + 0.01 THEN
    RAISE EXCEPTION 'payment exceeds invoice balance' USING ERRCODE = '22023';
  END IF;

  v_paid := round(COALESCE(v_invoice.amount_paid, 0) + v_amount, 2);
  v_balance := round(GREATEST(COALESCE(v_invoice.total, 0) - v_paid, 0), 2);
  v_status := CASE WHEN v_balance <= 0.01 THEN 'paid' ELSE 'partially_paid' END;

  INSERT INTO public.payments (
    business_id, invoice_id, amount, payment_type, payment_method, reference, date
  ) VALUES (
    v_tx.business_id, v_invoice.id, v_amount, 'receive', 'paystack',
    btrim(p_reference), (v_paid_at AT TIME ZONE 'UTC')::date
  ) RETURNING id INTO v_payment_id;

  UPDATE public.invoices
  SET amount_paid = v_paid,
      balance = v_balance,
      status = v_status,
      paid_at = CASE WHEN v_status = 'paid' THEN COALESCE(paid_at, v_paid_at) ELSE NULL END,
      updated_at = now()
  WHERE id = v_invoice.id AND business_id = v_tx.business_id;

  INSERT INTO public.payment_settlement_effects (
    payment_transaction_id, business_id, invoice_id, payment_id, amount, currency, settled_at
  ) VALUES (
    v_tx.id, v_tx.business_id, v_invoice.id, v_payment_id, v_amount,
    upper(v_tx.currency), v_paid_at
  );

  UPDATE public.payment_transactions
  SET status = 'success',
      verified_at = now(),
      paid_at = v_paid_at,
      metadata = COALESCE(metadata, '{}'::jsonb) || COALESCE(p_provider_metadata, '{}'::jsonb),
      updated_at = now()
  WHERE id = v_tx.id;

  IF p_event_id IS NOT NULL THEN
    UPDATE public.payment_webhook_events
    SET processed_at = now(), processing_result = 'processed', error = NULL
    WHERE provider = 'paystack' AND event_id = p_event_id;
  END IF;

  RETURN jsonb_build_object(
    'ok', true, 'idempotent', false, 'payment_id', v_payment_id,
    'invoice_id', v_invoice.id, 'amount_paid', v_paid,
    'balance', v_balance, 'status', v_status
  );
END;
$$;

REVOKE ALL ON FUNCTION public.settle_paystack_invoice_payment(text,timestamptz,jsonb,text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.settle_paystack_invoice_payment(text,timestamptz,jsonb,text)
  TO service_role;

COMMENT ON FUNCTION public.settle_paystack_invoice_payment(text,timestamptz,jsonb,text) IS
  'Atomically settles a verified Paystack invoice payment: payment row, invoice balance/status/paid_at, settlement effect, and authoritative payment_transactions success. Service-role only; replay-safe.';
