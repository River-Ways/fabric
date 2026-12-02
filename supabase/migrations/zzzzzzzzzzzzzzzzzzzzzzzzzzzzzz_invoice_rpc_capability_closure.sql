-- Final capability closure for SECURITY DEFINER invoice mutation RPCs.
-- Keep this filename after all existing z-prefixed closures: dated migrations
-- and 998_create_all_missing_tables.sql must not be able to re-grant or replace
-- these security-sensitive definitions afterward.
--
-- Capability contract mirrors src/lib/permissions.ts:
--   invoices.create  -> owner, admin, manager
--   invoices.approve -> owner, admin
-- Functional roles are deliberately not accepted as the core security boundary.

BEGIN;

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
AS $$
DECLARE
  v_staff RECORD;
  v_bid UUID;
  v_membership_count INTEGER;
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
BEGIN
  -- Resolve identity inside the requested business. get_current_staff()
  -- returns every active membership; SELECT INTO without a target-business
  -- predicate silently picks an arbitrary subsidiary for multi-business users.
  IF p_business_id IS NULL THEN
    SELECT COUNT(*) INTO v_membership_count
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true);
    IF v_membership_count <> 1 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'BUSINESS_CONTEXT_REQUIRED');
    END IF;
    SELECT s.* INTO v_staff
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true)
    ORDER BY s.id
    LIMIT 1;
  ELSE
    SELECT COUNT(*) INTO v_membership_count
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = p_business_id
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true);
    IF v_membership_count <> 1 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
    END IF;
    SELECT s.* INTO v_staff
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = p_business_id
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true);
  END IF;

  IF NOT FOUND OR v_staff.business_id IS NULL
     OR COALESCE(v_staff.role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  v_bid := v_staff.business_id;

  -- A manager may create for themselves. Cross-employee attribution is a
  -- delegation capability reserved to owner/admin, not a caller-controlled ID.
  IF p_staff_id IS NOT NULL AND p_staff_id IS DISTINCT FROM v_staff.id
     AND COALESCE(v_staff.role, '') NOT IN ('owner', 'admin') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;
  IF p_staff_id IS NOT NULL AND NOT EXISTS (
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
  IF p_items IS NULL OR jsonb_typeof(p_items) IS DISTINCT FROM 'array' THEN
    RETURN jsonb_build_object('ok', false, 'error', 'ITEMS_REQUIRED');
  END IF;
  IF jsonb_array_length(p_items) = 0 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'ITEMS_REQUIRED');
  END IF;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_qty := COALESCE((v_item->>'quantity')::int, 1);
    v_unit_price := COALESCE((v_item->>'unit_price')::numeric, 0);
    IF v_qty <= 0 OR v_unit_price < 0 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'INVALID_LINE_ITEM');
    END IF;
    v_line_total := v_qty * v_unit_price;
    v_subtotal := v_subtotal + v_line_total;
  END LOOP;

  IF COALESCE(p_vat_rate, 0) < 0 OR COALESCE(p_wht_rate, 0) < 0
     OR COALESCE(p_vat_rate, 0) > 1 OR COALESCE(p_wht_rate, 0) > 1 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_TAX_RATE');
  END IF;

  v_vat_amount := ROUND(v_subtotal * COALESCE(p_vat_rate, 0), 2);
  v_wht_amount := CASE WHEN p_apply_wht
    THEN ROUND(v_subtotal * COALESCE(p_wht_rate, 0), 2) ELSE 0 END;
  v_total := v_subtotal + v_vat_amount;
  IF v_total < 0 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_TOTAL');
  END IF;

  v_invoice_number := COALESCE(
    NULLIF(btrim(p_invoice_number), ''),
    'INV-' || to_char(NOW(), 'YYMMDDHHMISS')
  );

  INSERT INTO public.invoices (
    business_id, invoice_number, client_name, client_email, client_address,
    job_reference, subtotal, vat_rate, vat_amount, wht_rate, wht_amount,
    total, amount_paid, balance, status, issue_date, due_date, is_proforma,
    notes, currency, staff_id
  ) VALUES (
    v_bid, v_invoice_number, p_client_name, p_client_email, p_client_address,
    p_job_reference, v_subtotal, COALESCE(p_vat_rate, 0), v_vat_amount,
    CASE WHEN p_apply_wht THEN COALESCE(p_wht_rate, 0) ELSE 0 END,
    v_wht_amount, v_total, 0, v_total, 'draft', CURRENT_DATE, p_due_date,
    p_is_proforma, p_notes, p_currency, COALESCE(p_staff_id, v_staff.id)
  ) RETURNING id INTO v_invoice_id;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_qty := COALESCE((v_item->>'quantity')::int, 1);
    v_unit_price := COALESCE((v_item->>'unit_price')::numeric, 0);
    v_line_total := v_qty * v_unit_price;
    INSERT INTO public.invoice_items(invoice_id, description, quantity, unit_price, total)
    VALUES (v_invoice_id, v_item->>'description', v_qty, v_unit_price, v_line_total);
  END LOOP;

  RETURN jsonb_build_object(
    'ok', true, 'invoice_id', v_invoice_id, 'invoice_number', v_invoice_number,
    'subtotal', v_subtotal, 'vat_amount', v_vat_amount,
    'wht_amount', v_wht_amount, 'total', v_total, 'balance', v_total
  );
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'create_invoice failed: %', SQLERRM;
  RETURN jsonb_build_object('ok', false, 'error', 'INVOICE_CREATE_FAILED');
END;
$$;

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
SET search_path = public, pg_temp
AS $$
DECLARE
  v_staff RECORD;
  v_bid UUID;
  v_membership_count INTEGER;
  v_invoice RECORD;
  v_existing RECORD;
  v_new_paid NUMERIC(12,2);
  v_new_balance NUMERIC(12,2);
  v_new_status TEXT;
  v_payment_id UUID;
  v_ref TEXT;
  v_method TEXT;
BEGIN
  -- Resolve the actor against the invoice business, never an arbitrary
  -- membership returned by get_current_staff().
  IF p_business_id IS NULL THEN
    SELECT COUNT(*) INTO v_membership_count
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true);
    IF v_membership_count <> 1 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'BUSINESS_CONTEXT_REQUIRED');
    END IF;
    SELECT s.* INTO v_staff
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true)
    ORDER BY s.id
    LIMIT 1;
  ELSE
    SELECT COUNT(*) INTO v_membership_count
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = p_business_id
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true);
    IF v_membership_count <> 1 THEN
      RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
    END IF;
    SELECT s.* INTO v_staff
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = p_business_id
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true);
  END IF;

  IF NOT FOUND OR v_staff.business_id IS NULL
     OR COALESCE(v_staff.role, '') NOT IN ('owner', 'admin') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'NOT_AUTHORIZED');
  END IF;

  v_bid := v_staff.business_id;
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount > 999999999999.99 THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_AMOUNT');
  END IF;

  v_method := lower(COALESCE(NULLIF(btrim(p_payment_method), ''), 'manual'));
  IF v_method NOT IN ('manual', 'cash', 'bank_transfer', 'mobile_money', 'card', 'cheque', 'paystack', 'flutterwave', 'transfer', 'pos', 'other') THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVALID_PAYMENT_METHOD');
  END IF;
  v_ref := NULLIF(left(btrim(COALESCE(p_reference, '')), 255), '');
  IF v_ref IS NOT NULL THEN
    -- Serialize retries for the same business/invoice/provider reference so
    -- two concurrent RPC calls cannot both pass the idempotency lookup.
    PERFORM pg_advisory_xact_lock(
      hashtextextended(v_bid::text || ':' || v_ref, 0)
    );
  END IF;

  SELECT * INTO v_invoice
  FROM public.invoices
  WHERE id = p_invoice_id AND business_id = v_bid
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', false, 'error', 'INVOICE_NOT_FOUND');
  END IF;

  IF v_ref IS NOT NULL THEN
    SELECT id, amount, payment_method, reference, invoice_id INTO v_existing
    FROM public.payments
    WHERE business_id = v_bid AND reference = v_ref
    ORDER BY date DESC, id DESC
    LIMIT 1;
    IF FOUND THEN
      IF v_existing.amount IS DISTINCT FROM p_amount
         OR v_existing.payment_method IS DISTINCT FROM v_method
         OR v_existing.invoice_id IS DISTINCT FROM p_invoice_id THEN
        RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_REFERENCE_CONFLICT');
      END IF;
      RETURN jsonb_build_object(
        'ok', true, 'idempotent', true, 'payment_id', v_existing.id,
        'amount_paid', v_invoice.amount_paid, 'balance', v_invoice.balance,
        'status', v_invoice.status
      );
    END IF;
  END IF;

  IF p_amount > GREATEST(COALESCE(v_invoice.total, 0) - COALESCE(v_invoice.amount_paid, 0), 0) THEN
    RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_EXCEEDS_BALANCE');
  END IF;

  v_new_paid := COALESCE(v_invoice.amount_paid, 0) + p_amount;
  v_new_balance := GREATEST(COALESCE(v_invoice.total, 0) - v_new_paid, 0);
  v_new_status := CASE
    WHEN v_new_balance <= 0 THEN 'paid'
    WHEN v_new_balance < COALESCE(v_invoice.total, 0) THEN 'partially_paid'
    ELSE v_invoice.status
  END;

  UPDATE public.invoices
  SET amount_paid = v_new_paid, balance = v_new_balance, status = v_new_status
  WHERE id = p_invoice_id AND business_id = v_bid;

  INSERT INTO public.payments(
    business_id, invoice_id, amount, payment_method, reference, date
  ) VALUES (
    v_bid, p_invoice_id, p_amount, v_method, v_ref, CURRENT_DATE
  ) RETURNING id INTO v_payment_id;

  RETURN jsonb_build_object(
    'ok', true, 'payment_id', v_payment_id, 'amount_paid', v_new_paid,
    'balance', v_new_balance, 'status', v_new_status
  );
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'record_invoice_payment failed: %', SQLERRM;
  RETURN jsonb_build_object('ok', false, 'error', 'PAYMENT_RECORD_FAILED');
END;
$$;

REVOKE EXECUTE ON FUNCTION public.create_invoice(TEXT, JSONB, NUMERIC, BOOLEAN, NUMERIC, TEXT, TEXT, TEXT, TEXT, TIMESTAMPTZ, BOOLEAN, TEXT, TEXT, UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_invoice(TEXT, JSONB, NUMERIC, BOOLEAN, NUMERIC, TEXT, TEXT, TEXT, TEXT, TIMESTAMPTZ, BOOLEAN, TEXT, TEXT, UUID, UUID) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.record_invoice_payment(UUID, NUMERIC, TEXT, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_invoice_payment(UUID, NUMERIC, TEXT, TEXT, UUID) TO authenticated;

-- Fail closed if a future migration reintroduces an unauthorized definition.
DO $assert$
DECLARE
  v_create text;
  v_payment text;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_invoice(text,jsonb,numeric,boolean,numeric,text,text,text,text,timestamp with time zone,boolean,text,text,uuid,uuid)'::regprocedure
  ) INTO v_create;
  SELECT pg_get_functiondef(
    'public.record_invoice_payment(uuid,numeric,text,text,uuid)'::regprocedure
  ) INTO v_payment;

  IF position('COALESCE(V_STAFF.ROLE, '''') NOT IN (''OWNER'', ''ADMIN'', ''MANAGER'')' IN upper(v_create)) = 0
     OR position('COALESCE(V_STAFF.ROLE, '''') NOT IN (''OWNER'', ''ADMIN'')' IN upper(v_payment)) = 0
     OR position('P_STAFF_ID IS DISTINCT FROM V_STAFF.ID' IN upper(v_create)) = 0 THEN
    RAISE EXCEPTION 'invoice RPC capability closure assertion failed';
  END IF;
END;
$assert$;

COMMIT;
