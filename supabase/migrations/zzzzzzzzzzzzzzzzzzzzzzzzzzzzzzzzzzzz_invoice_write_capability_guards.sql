-- Enforce invoice create/payment capabilities at the database write boundary.
-- SECURITY DEFINER RPCs retain the caller's auth.uid(), so these triggers
-- protect direct table writes and privileged RPC writes alike. Trusted service
-- role settlement from verified payment providers remains available.
CREATE OR REPLACE FUNCTION public.enforce_invoice_write_capabilities()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_role text;
  v_staff_id uuid;
  v_invoice_business_id uuid;
BEGIN
  IF auth.role() = 'service_role' THEN
    RETURN NEW;
  END IF;

  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;

  IF TG_TABLE_NAME = 'invoices' AND TG_OP = 'INSERT' THEN
    SELECT s.role, s.id
      INTO v_role, v_staff_id
      FROM public.staff AS s
     WHERE s.user_id = auth.uid()
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
     ORDER BY CASE s.role
       WHEN 'owner' THEN 5 WHEN 'admin' THEN 4 WHEN 'manager' THEN 3
       WHEN 'team_lead' THEN 2 ELSE 1 END DESC
     LIMIT 1;

    IF v_role IS NULL OR v_role NOT IN ('owner', 'admin', 'manager') THEN
      RAISE EXCEPTION 'INVOICE_CREATE_FORBIDDEN' USING ERRCODE = '42501';
    END IF;

    IF NEW.staff_id IS NOT NULL
       AND NEW.staff_id IS DISTINCT FROM v_staff_id
       AND v_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'INVOICE_STAFF_DELEGATION_FORBIDDEN' USING ERRCODE = '42501';
    END IF;

    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'invoices' AND TG_OP = 'UPDATE'
     AND NEW.amount_paid IS DISTINCT FROM OLD.amount_paid THEN
    SELECT s.role
      INTO v_role
      FROM public.staff AS s
     WHERE s.user_id = auth.uid()
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
     ORDER BY CASE s.role
       WHEN 'owner' THEN 5 WHEN 'admin' THEN 4 ELSE 1 END DESC
     LIMIT 1;

    IF v_role IS NULL OR v_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'INVOICE_PAYMENT_FORBIDDEN' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'payments' AND TG_OP = 'INSERT'
     AND NEW.invoice_id IS NOT NULL THEN
    SELECT i.business_id INTO v_invoice_business_id
      FROM public.invoices AS i
     WHERE i.id = NEW.invoice_id;

    IF v_invoice_business_id IS NULL
       OR v_invoice_business_id IS DISTINCT FROM NEW.business_id THEN
      RAISE EXCEPTION 'INVOICE_PAYMENT_TENANT_MISMATCH' USING ERRCODE = '42501';
    END IF;

    SELECT s.role
      INTO v_role
      FROM public.staff AS s
     WHERE s.user_id = auth.uid()
       AND s.business_id = NEW.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
     ORDER BY CASE s.role
       WHEN 'owner' THEN 5 WHEN 'admin' THEN 4 ELSE 1 END DESC
     LIMIT 1;

    IF v_role IS NULL OR v_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'INVOICE_PAYMENT_FORBIDDEN' USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.enforce_invoice_write_capabilities() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS enforce_invoice_create_capability ON public.invoices;
CREATE TRIGGER enforce_invoice_create_capability
BEFORE INSERT ON public.invoices
FOR EACH ROW EXECUTE FUNCTION public.enforce_invoice_write_capabilities();

DROP TRIGGER IF EXISTS enforce_invoice_payment_capability ON public.invoices;
CREATE TRIGGER enforce_invoice_payment_capability
BEFORE UPDATE OF amount_paid ON public.invoices
FOR EACH ROW
WHEN (NEW.amount_paid IS DISTINCT FROM OLD.amount_paid)
EXECUTE FUNCTION public.enforce_invoice_write_capabilities();

DROP TRIGGER IF EXISTS enforce_invoice_payment_record_capability ON public.payments;
CREATE TRIGGER enforce_invoice_payment_record_capability
BEFORE INSERT ON public.payments
FOR EACH ROW
WHEN (NEW.invoice_id IS NOT NULL)
EXECUTE FUNCTION public.enforce_invoice_write_capabilities();

-- One transactional invoice-payment path for authenticated owners/admins and
-- verified provider settlement. Both webhook and browser verification call
-- this RPC so invoice balance + accounting row commit or roll back together.
CREATE OR REPLACE FUNCTION public.record_invoice_payment(
  p_invoice_id UUID,
  p_amount NUMERIC,
  p_payment_method TEXT DEFAULT 'manual',
  p_reference TEXT DEFAULT NULL,
  p_business_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_staff RECORD;
  v_bid UUID;
  v_invoice RECORD;
  v_existing RECORD;
  v_ledger RECORD;
  v_new_paid NUMERIC(12,2);
  v_new_balance NUMERIC(12,2);
  v_new_status TEXT;
  v_payment_id UUID;
BEGIN
  IF auth.role() = 'service_role' THEN
    IF p_business_id IS NULL
       OR p_payment_method IS DISTINCT FROM 'paystack'
       OR NULLIF(BTRIM(p_reference), '') IS NULL THEN
      RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
    END IF;
    v_bid := p_business_id;
  ELSE
    SELECT * INTO v_staff FROM public.get_current_staff() LIMIT 1;
    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
    END IF;
    v_bid := v_staff.business_id;
    IF p_business_id IS NOT NULL AND p_business_id IS DISTINCT FROM v_bid THEN
      RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
    END IF;
    IF v_staff.role NOT IN ('owner', 'admin') THEN
      RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
    END IF;
  END IF;

  SELECT * INTO v_invoice
    FROM public.invoices
   WHERE id = p_invoice_id
     AND business_id = v_bid
   FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVOICE_NOT_FOUND');
  END IF;

  IF p_amount IS NULL OR p_amount <= 0 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_AMOUNT');
  END IF;

  IF p_payment_method = 'paystack' THEN
    SELECT * INTO v_ledger
      FROM public.payment_transactions
     WHERE provider = 'paystack'
       AND provider_reference = BTRIM(p_reference)
       AND business_id = v_bid
       AND status = 'success'
     FOR UPDATE;

    IF NOT FOUND THEN
      RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_NOT_VERIFIED');
    END IF;
    IF v_ledger.metadata->>'invoice_id' IS DISTINCT FROM p_invoice_id::text THEN
      RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_INVOICE_MISMATCH');
    END IF;
    IF v_ledger.amount_cents::numeric IS DISTINCT FROM p_amount * 100 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_AMOUNT_MISMATCH');
    END IF;
    IF COALESCE(v_invoice.currency, 'NGN') IS DISTINCT FROM COALESCE(v_ledger.currency, 'NGN') THEN
      RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_CURRENCY_MISMATCH');
    END IF;
  END IF;

  IF NULLIF(BTRIM(p_reference), '') IS NOT NULL THEN
    SELECT id, amount, payment_method, reference
      INTO v_existing
      FROM public.payments
     WHERE business_id = v_bid
       AND invoice_id = p_invoice_id
       AND reference = BTRIM(p_reference)
     ORDER BY date DESC, id DESC
     LIMIT 1;

    IF FOUND THEN
      IF v_existing.amount IS DISTINCT FROM p_amount
         OR v_existing.payment_method IS DISTINCT FROM p_payment_method THEN
        RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_REFERENCE_CONFLICT');
      END IF;
      RETURN jsonb_build_object(
        'ok', true,
        'idempotent', true,
        'payment_id', v_existing.id,
        'amount_paid', v_invoice.amount_paid,
        'balance', v_invoice.balance,
        'status', v_invoice.status
      );
    END IF;
  END IF;

  IF p_amount > GREATEST(COALESCE(v_invoice.total, 0) - COALESCE(v_invoice.amount_paid, 0), 0) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_EXCEEDS_BALANCE');
  END IF;

  v_new_paid := COALESCE(v_invoice.amount_paid, 0) + p_amount;
  v_new_balance := v_invoice.total - v_new_paid;
  v_new_status := CASE
    WHEN v_new_balance <= 0 THEN 'paid'
    WHEN v_new_balance < v_invoice.total THEN 'sent'
    ELSE v_invoice.status
  END;

  UPDATE public.invoices
     SET amount_paid = v_new_paid,
         balance = v_new_balance,
         status = v_new_status,
         updated_at = NOW()
   WHERE id = p_invoice_id
     AND business_id = v_bid;

  IF p_payment_method = 'paystack' THEN
    INSERT INTO public.payments (
      business_id, invoice_id, amount, payment_method, reference, date,
      type, method, description, status, allocation_status, provider,
      currency, provider_reference, payment_type, idempotency_key
    )
    VALUES (
      v_bid, p_invoice_id, p_amount, p_payment_method,
      NULLIF(BTRIM(p_reference), ''), CURRENT_DATE,
      'receive', 'paystack', 'Paystack invoice payment', 'completed',
      'allocated', 'paystack', COALESCE(v_invoice.currency, 'NGN'),
      BTRIM(p_reference), 'invoice', 'paystack:' || BTRIM(p_reference)
    )
    RETURNING id INTO v_payment_id;
  ELSE
    INSERT INTO public.payments (
      business_id, invoice_id, amount, payment_method, reference, date
    )
    VALUES (
      v_bid, p_invoice_id, p_amount, p_payment_method,
      NULLIF(BTRIM(p_reference), ''), CURRENT_DATE
    )
    RETURNING id INTO v_payment_id;
  END IF;

  RETURN jsonb_build_object(
    'ok', true,
    'payment_id', v_payment_id,
    'amount_paid', v_new_paid,
    'balance', v_new_balance,
    'status', v_new_status
  );
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'record_invoice_payment failed: %', SQLERRM;
  RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_RECORD_FAILED');
END;
$$;

REVOKE ALL ON FUNCTION public.record_invoice_payment(UUID, NUMERIC, TEXT, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_invoice_payment(UUID, NUMERIC, TEXT, TEXT, UUID) TO authenticated, service_role;
