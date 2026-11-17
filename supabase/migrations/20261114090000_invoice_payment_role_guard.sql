-- The UI permission matrix grants invoice creation only to owner/admin/manager.
-- SECURITY DEFINER bypasses table RLS, so enforce that role contract here too.
CREATE OR REPLACE FUNCTION public.create_invoice(
  p_client_name TEXT,
  p_items JSONB,
  p_vat_rate NUMERIC DEFAULT 0,
  p_apply_wht BOOLEAN DEFAULT FALSE,
  p_wht_rate NUMERIC DEFAULT 0.05,
  p_client_email TEXT DEFAULT NULL,
  p_client_address TEXT DEFAULT NULL,
  p_job_reference TEXT DEFAULT NULL,
  p_invoice_number TEXT DEFAULT NULL,
  p_due_date TIMESTAMPTZ DEFAULT NULL,
  p_is_proforma BOOLEAN DEFAULT FALSE,
  p_notes TEXT DEFAULT NULL,
  p_currency TEXT DEFAULT NULL,
  p_staff_id UUID DEFAULT NULL,
  p_business_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_staff RECORD;
  v_bid UUID;
  v_item JSONB;
  v_subtotal NUMERIC(12,2) := 0;
  v_vat_amount NUMERIC(12,2) := 0;
  v_wht_amount NUMERIC(12,2) := 0;
  v_total NUMERIC(12,2) := 0;
  v_invoice_id UUID;
  v_invoice_number TEXT;
  v_qty INT;
  v_unit_price NUMERIC(12,2);
  v_line_total NUMERIC(12,2);
  v_actor_count INTEGER;
BEGIN
  -- Resolve the explicit target business. A caller with several active
  -- memberships must never inherit whichever row SELECT INTO happens to find.
  SELECT COUNT(*) INTO v_actor_count
    FROM public.get_current_staff() s
   WHERE p_business_id IS NULL OR s.business_id = p_business_id;
  IF v_actor_count <> 1 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  SELECT * INTO v_staff
    FROM public.get_current_staff() s
   WHERE p_business_id IS NULL OR s.business_id = p_business_id;
  IF NOT FOUND
     OR v_staff.business_id IS NULL
     OR COALESCE(v_staff.role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  v_bid := v_staff.business_id;

  IF p_staff_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1 FROM public.staff s
        WHERE s.id = p_staff_id
          AND s.business_id = v_bid
          AND COALESCE(s.is_active, true)
          AND COALESCE(s.active, true)
     ) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  IF COALESCE(p_client_name, '') = '' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'CLIENT_REQUIRED');
  END IF;
  IF COALESCE(jsonb_array_length(p_items), 0) = 0 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'ITEMS_REQUIRED');
  END IF;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_qty := COALESCE((v_item->>'quantity')::int, 1);
    v_unit_price := COALESCE((v_item->>'unit_price')::numeric, 0);
    v_line_total := GREATEST(v_qty * v_unit_price, 0);
    v_subtotal := v_subtotal + v_line_total;
  END LOOP;

  v_vat_amount := ROUND(v_subtotal * COALESCE(p_vat_rate, 0), 2);
  v_wht_amount := CASE
    WHEN p_apply_wht THEN ROUND(v_subtotal * COALESCE(p_wht_rate, 0), 2)
    ELSE 0
  END;
  v_total := v_subtotal + v_vat_amount;
  IF v_total < 0 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_TOTAL');
  END IF;

  v_invoice_number := COALESCE(
    p_invoice_number,
    'INV-' || to_char(NOW(), 'YYMMDDHHMISS')
  );

  INSERT INTO public.invoices (
    business_id, invoice_number, client_name, client_email, client_address,
    job_reference, subtotal, vat_rate, vat_amount, wht_rate, wht_amount,
    total, amount_paid, balance, status, issue_date, due_date, is_proforma,
    notes, currency, staff_id
  )
  VALUES (
    v_bid, v_invoice_number, p_client_name, p_client_email, p_client_address,
    p_job_reference, v_subtotal, COALESCE(p_vat_rate, 0), v_vat_amount,
    CASE WHEN p_apply_wht THEN COALESCE(p_wht_rate, 0) ELSE 0 END,
    v_wht_amount, v_total, 0, v_total, 'draft', CURRENT_DATE, p_due_date,
    p_is_proforma, p_notes, p_currency, COALESCE(p_staff_id, v_staff.id)
  )
  RETURNING id INTO v_invoice_id;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_qty := COALESCE((v_item->>'quantity')::int, 1);
    v_unit_price := COALESCE((v_item->>'unit_price')::numeric, 0);
    v_line_total := GREATEST(v_qty * v_unit_price, 0);
    INSERT INTO public.invoice_items (
      invoice_id, description, quantity, unit_price, total
    )
    VALUES (
      v_invoice_id, v_item->>'description', v_qty, v_unit_price, v_line_total
    );
  END LOOP;

  RETURN jsonb_build_object(
    'ok', true,
    'invoice_id', v_invoice_id,
    'invoice_number', v_invoice_number,
    'subtotal', v_subtotal,
    'vat_amount', v_vat_amount,
    'wht_amount', v_wht_amount,
    'total', v_total,
    'balance', v_total
  );
EXCEPTION
  WHEN OTHERS THEN
    RAISE NOTICE 'create_invoice failed: %', SQLERRM;
    RETURN jsonb_build_object('ok', false, 'error', 'INVOICE_CREATE_FAILED');
END;
$function$;

REVOKE ALL ON FUNCTION public.create_invoice(
  TEXT, JSONB, NUMERIC, BOOLEAN, NUMERIC, TEXT, TEXT, TEXT, TEXT,
  TIMESTAMPTZ, BOOLEAN, TEXT, TEXT, UUID, UUID
) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_invoice(
  TEXT, JSONB, NUMERIC, BOOLEAN, NUMERIC, TEXT, TEXT, TEXT, TEXT,
  TIMESTAMPTZ, BOOLEAN, TEXT, TEXT, UUID, UUID
) TO authenticated;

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
  v_actor_count INTEGER;
BEGIN
  -- The invoice's business is the authority boundary; resolve the actor in
  -- that business, or require exactly one membership when no business is sent.
  SELECT COUNT(*) INTO v_actor_count
    FROM public.get_current_staff() s
   WHERE p_business_id IS NULL OR s.business_id = p_business_id;
  IF v_actor_count <> 1 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  SELECT * INTO v_staff
    FROM public.get_current_staff() s
   WHERE p_business_id IS NULL OR s.business_id = p_business_id;
  IF NOT FOUND
     OR v_staff.business_id IS NULL
     OR COALESCE(v_staff.role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  v_bid := v_staff.business_id;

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

  -- Gateway rails must carry the provider's stable transaction reference.
  -- Without it, a retry cannot be distinguished from a second settlement.
  IF v_method IN ('paystack', 'flutterwave') AND v_ref IS NULL THEN
    RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_REFERENCE_REQUIRED');
  END IF;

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
    business_id, invoice_id, amount, payment_method, reference, date,
    status, paid_at
  )
  VALUES (
    v_bid, p_invoice_id, p_amount, v_method,
    v_ref, CURRENT_DATE, 'successful', NOW()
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
