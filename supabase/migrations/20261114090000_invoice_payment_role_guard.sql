-- Restore the financial-role authorization removed by the 2026-10-03
-- tenant-guard replacement. Tenant scope alone is not sufficient: only an
-- owner, admin or manager may record an invoice payment.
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
SET search_path = public, extensions, auth, storage, pg_temp
AS $function$
DECLARE
  v_staff RECORD;
  v_bid UUID;
  v_invoice RECORD;
  v_existing RECORD;
  v_new_paid NUMERIC(12,2);
  v_new_balance NUMERIC(12,2);
  v_new_status TEXT;
  v_payment_id UUID;
  v_method TEXT;
  v_ref TEXT;
BEGIN
  SELECT * INTO v_staff FROM public.get_current_staff();

  IF NOT FOUND
     OR v_staff.business_id IS NULL
     OR COALESCE(v_staff.role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  v_bid := v_staff.business_id;
  IF p_business_id IS NOT NULL AND p_business_id IS DISTINCT FROM v_bid THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  SELECT * INTO v_invoice
    FROM public.invoices
   WHERE id = p_invoice_id
     AND business_id = v_bid
   FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVOICE_NOT_FOUND');
  END IF;

  IF p_amount IS NULL OR p_amount <= 0 OR p_amount > 9999999999.99 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_AMOUNT');
  END IF;

  v_method := LOWER(BTRIM(COALESCE(p_payment_method, 'manual')));
  IF v_method NOT IN ('manual', 'cash', 'bank_transfer', 'card', 'paystack', 'flutterwave', 'transfer', 'pos', 'other') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_PAYMENT_METHOD');
  END IF;
  v_ref := NULLIF(LEFT(BTRIM(COALESCE(p_reference, '')), 255), '');

  IF v_ref IS NOT NULL THEN
    SELECT id, amount, payment_method, reference
      INTO v_existing
      FROM public.payments
     WHERE business_id = v_bid
       AND invoice_id = p_invoice_id
       AND reference = v_ref
     ORDER BY date DESC, id DESC
     LIMIT 1;

    IF FOUND THEN
      IF v_existing.amount IS DISTINCT FROM p_amount
         OR v_existing.payment_method IS DISTINCT FROM v_method THEN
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
         status = v_new_status
   WHERE id = p_invoice_id
     AND business_id = v_bid;

  INSERT INTO public.payments (
    business_id, invoice_id, amount, payment_method, reference, date
  )
  VALUES (
    v_bid, p_invoice_id, p_amount, v_method,
    v_ref, CURRENT_DATE
  )
  RETURNING id INTO v_payment_id;

  RETURN jsonb_build_object(
    'ok', true,
    'payment_id', v_payment_id,
    'amount_paid', v_new_paid,
    'balance', v_new_balance,
    'status', v_new_status
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', false, 'error', 'DUPLICATE_PAYMENT_REFERENCE');
  WHEN OTHERS THEN
    RAISE NOTICE 'record_invoice_payment failed: %', SQLERRM;
    RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_RECORD_FAILED');
END;
$function$;

REVOKE ALL ON FUNCTION public.record_invoice_payment(UUID, NUMERIC, TEXT, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_invoice_payment(UUID, NUMERIC, TEXT, TEXT, UUID) TO authenticated;
