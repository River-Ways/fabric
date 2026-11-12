-- Invoice payment recording must resolve the invoice tenant before actor authority.
-- Preserve the existing payment/ledger transition and response contract.
CREATE OR REPLACE FUNCTION public.record_invoice_payment(
  p_invoice_id uuid,
  p_amount numeric,
  p_payment_method text DEFAULT 'manual',
  p_reference text DEFAULT NULL,
  p_business_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_bid uuid;
  v_invoice public.invoices%ROWTYPE;
  v_existing public.payments%ROWTYPE;
  v_new_paid numeric(12,2);
  v_new_balance numeric(12,2);
  v_new_status text;
  v_payment_id uuid;
  v_method text;
  v_ref text;
BEGIN
  SELECT * INTO v_invoice
  FROM public.invoices
  WHERE id = p_invoice_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok',false,'error','INVOICE_NOT_FOUND');
  END IF;

  v_bid := v_invoice.business_id;
  IF p_business_id IS NOT NULL AND p_business_id IS DISTINCT FROM v_bid THEN
    RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED');
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_bid
    AND COALESCE(s.is_active, s.active, true) = true
    AND COALESCE(s.active, s.is_active, true) = true
  LIMIT 1;

  IF v_staff.id IS NULL OR v_staff.role NOT IN ('owner','admin','manager') THEN
    RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED');
  END IF;

  IF p_amount IS NULL OR p_amount <= 0 OR p_amount > 999999999999.99 THEN
    RETURN jsonb_build_object('ok',false,'error','INVALID_AMOUNT');
  END IF;

  v_method := lower(btrim(COALESCE(p_payment_method,'manual')));
  IF v_method NOT IN ('manual','cash','bank_transfer','card','paystack','flutterwave','transfer','pos','other') THEN
    RETURN jsonb_build_object('ok',false,'error','INVALID_PAYMENT_METHOD');
  END IF;

  v_ref := nullif(left(btrim(COALESCE(p_reference,'')),255),'');
  IF v_ref IS NOT NULL THEN
    SELECT * INTO v_existing
    FROM public.payments
    WHERE business_id = v_bid
      AND invoice_id = p_invoice_id
      AND reference = v_ref
    ORDER BY date DESC, id DESC
    LIMIT 1;
    IF FOUND THEN
      IF v_existing.amount IS DISTINCT FROM p_amount
         OR v_existing.payment_method IS DISTINCT FROM v_method THEN
        RETURN jsonb_build_object('ok',false,'error','PAYMENT_REFERENCE_CONFLICT');
      END IF;
      RETURN jsonb_build_object(
        'ok',true,'idempotent',true,'payment_id',v_existing.id,
        'amount_paid',v_invoice.amount_paid,'balance',v_invoice.balance,
        'status',v_invoice.status
      );
    END IF;
  END IF;

  IF p_amount > GREATEST(v_invoice.total - COALESCE(v_invoice.amount_paid,0),0) THEN
    RETURN jsonb_build_object('ok',false,'error','OVERPAYMENT_NOT_ALLOWED');
  END IF;

  v_new_paid := COALESCE(v_invoice.amount_paid,0) + p_amount;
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

  INSERT INTO public.payments(
    business_id,invoice_id,amount,payment_method,reference,date
  )
  VALUES (v_bid,p_invoice_id,p_amount,v_method,v_ref,CURRENT_DATE)
  RETURNING id INTO v_payment_id;

  RETURN jsonb_build_object(
    'ok',true,'payment_id',v_payment_id,'amount_paid',v_new_paid,
    'balance',v_new_balance,'status',v_new_status
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok',false,'error','DUPLICATE_PAYMENT_REFERENCE');
  WHEN OTHERS THEN
    RAISE NOTICE 'record_invoice_payment failed: %',SQLERRM;
    RETURN jsonb_build_object('ok',false,'error','PAYMENT_RECORD_FAILED');
END;
$$;

REVOKE ALL ON FUNCTION public.record_invoice_payment(uuid,numeric,text,text,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.record_invoice_payment(uuid,numeric,text,text,uuid) TO authenticated;
