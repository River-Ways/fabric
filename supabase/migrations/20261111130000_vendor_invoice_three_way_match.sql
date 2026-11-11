-- Three-way vendor invoice matching: PO commitments, accepted goods receipts,
-- and the vendor's invoice amount must agree before the invoice is match-approved.
ALTER TABLE public.vendor_invoices
  ADD COLUMN IF NOT EXISTS matched_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS dispute_reason TEXT;

CREATE INDEX IF NOT EXISTS idx_vendor_invoices_business_created
  ON public.vendor_invoices(business_id, created_at DESC);

DROP POLICY IF EXISTS "vi_business_all" ON public.vendor_invoices;
CREATE POLICY "vi_business_select_finance_approver"
  ON public.vendor_invoices FOR SELECT
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = vendor_invoices.business_id
      AND s.role IN ('owner', 'admin', 'manager')
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ));

REVOKE INSERT, UPDATE, DELETE ON public.vendor_invoices FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.vendor_invoices TO authenticated;

CREATE OR REPLACE FUNCTION public.record_vendor_invoice(
  p_po_id UUID,
  p_invoice_number TEXT,
  p_amount NUMERIC,
  p_currency TEXT,
  p_invoice_date DATE DEFAULT NULL,
  p_due_date DATE DEFAULT NULL,
  p_notes TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_po public.purchase_orders%ROWTYPE;
  v_actor_id UUID;
  v_actor_role TEXT;
  v_vendor_business UUID;
  v_invoice_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR round(p_amount, 2) <= 0 THEN
    RAISE EXCEPTION 'Invoice amount must be greater than zero after currency rounding';
  END IF;
  IF length(BTRIM(COALESCE(p_invoice_number, ''))) NOT BETWEEN 3 AND 120 THEN
    RAISE EXCEPTION 'Vendor invoice number must contain 3 to 120 characters';
  END IF;
  IF upper(BTRIM(COALESCE(p_currency, ''))) !~ '^[A-Z]{3}

  SELECT po.* INTO v_po
  FROM public.purchase_orders po
  WHERE po.id = p_po_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Purchase order not found'; END IF;

  SELECT s.id, s.role INTO v_actor_id, v_actor_role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_po.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN RAISE EXCEPTION 'You are not an active member of this purchase-order business'; END IF;
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can record vendor invoices';
  END IF;

  SELECT v.business_id INTO v_vendor_business
  FROM public.vendors v
  WHERE v.id = v_po.vendor_id AND v.is_active = true;
  IF v_vendor_business IS DISTINCT FROM v_po.business_id THEN
    RAISE EXCEPTION 'Purchase-order vendor is inactive or outside this business';
  END IF;

  IF v_po.status NOT IN ('partially_received', 'received') THEN
    RAISE EXCEPTION 'A vendor invoice can only be recorded after goods have been received';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.goods_receipts gr
    JOIN public.goods_receipt_lines grl ON grl.goods_receipt_id = gr.id
    WHERE gr.po_id = v_po.id
      AND gr.business_id = v_po.business_id
  ) THEN
    RAISE EXCEPTION 'No goods-receipt evidence exists for this purchase order';
  END IF;

  IF upper(COALESCE(v_po.currency, 'NGN')) <> upper(BTRIM(p_currency)) THEN
    RAISE EXCEPTION 'Invoice currency must match the purchase order currency';
  END IF;

  -- Serialize supplier-reference checks so concurrent submissions cannot
  -- create the same invoice number twice for one business/vendor pair.
  PERFORM pg_advisory_xact_lock(
    hashtext(v_po.business_id::TEXT),
    hashtext(v_po.vendor_id::TEXT)
  );

  IF EXISTS (
    SELECT 1 FROM public.vendor_invoices vi
    WHERE vi.business_id = v_po.business_id
      AND vi.vendor_id = v_po.vendor_id
      AND lower(BTRIM(vi.invoice_number)) = lower(BTRIM(p_invoice_number))
      AND vi.status <> 'voided'
  ) THEN
    RAISE EXCEPTION 'This vendor invoice number has already been recorded';
  END IF;

  INSERT INTO public.vendor_invoices (
    business_id, po_id, vendor_id, invoice_number, amount, currency,
    invoice_date, due_date, notes, status
  ) VALUES (
    v_po.business_id, v_po.id, v_po.vendor_id, BTRIM(p_invoice_number),
    round(p_amount, 2), upper(BTRIM(p_currency)), p_invoice_date, p_due_date,
    NULLIF(BTRIM(COALESCE(p_notes, '')), ''), 'pending_match'
  )
  RETURNING id INTO v_invoice_id;

  RETURN v_invoice_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.match_vendor_invoice(p_invoice_id UUID)
RETURNS TABLE (invoice_id UUID, status TEXT, received_value NUMERIC, invoice_amount NUMERIC, variance NUMERIC)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_invoice public.vendor_invoices%ROWTYPE;
  v_actor_id UUID;
  v_received_value NUMERIC;
  v_po_vendor UUID;
  v_po_business UUID;
  v_po_currency TEXT;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;

  SELECT vi.* INTO v_invoice
  FROM public.vendor_invoices vi
  WHERE vi.id = p_invoice_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Vendor invoice not found'; END IF;

  SELECT s.id INTO v_actor_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_invoice.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN RAISE EXCEPTION 'You are not an active member of this invoice business'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id = v_actor_id AND s.role IN ('owner', 'admin', 'manager')) THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can match vendor invoices';
  END IF;

  IF v_invoice.status <> 'pending_match' THEN
    RAISE EXCEPTION 'Only pending invoices can be matched';
  END IF;
  IF v_invoice.po_id IS NULL THEN RAISE EXCEPTION 'Invoice is not linked to a purchase order'; END IF;

  SELECT po.vendor_id, po.business_id, upper(COALESCE(po.currency, 'NGN'))
  INTO v_po_vendor, v_po_business, v_po_currency
  FROM public.purchase_orders po
  WHERE po.id = v_invoice.po_id
  FOR UPDATE;

  IF v_po_vendor IS DISTINCT FROM v_invoice.vendor_id
     OR v_po_business IS DISTINCT FROM v_invoice.business_id THEN
    RAISE EXCEPTION 'Invoice, purchase order, vendor and business do not agree';
  END IF;
  IF v_po_currency IS DISTINCT FROM upper(v_invoice.currency) THEN
    RAISE EXCEPTION 'Invoice currency does not match the purchase order';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.purchase_order_items pi
    LEFT JOIN (
      SELECT grl.po_item_id, SUM(grl.quantity_received) AS receipt_quantity
      FROM public.goods_receipt_lines grl
      JOIN public.goods_receipts gr ON gr.id = grl.goods_receipt_id
      WHERE gr.po_id = v_invoice.po_id
        AND gr.business_id = v_invoice.business_id
      GROUP BY grl.po_item_id
    ) received ON received.po_item_id = pi.id
    WHERE pi.po_id = v_invoice.po_id
      AND COALESCE(received.receipt_quantity, 0) <> pi.received_quantity
  ) THEN
    RAISE EXCEPTION 'Goods-receipt evidence does not reconcile with purchase-order received quantities';
  END IF;

  SELECT round(COALESCE(SUM(grl.quantity_received * pi.unit_price), 0), 2)
  INTO v_received_value
  FROM public.goods_receipts gr
  JOIN public.goods_receipt_lines grl ON grl.goods_receipt_id = gr.id
  JOIN public.purchase_order_items pi ON pi.id = grl.po_item_id
  WHERE gr.po_id = v_invoice.po_id
    AND gr.business_id = v_invoice.business_id
    AND pi.po_id = v_invoice.po_id;

  IF v_received_value <= 0 THEN RAISE EXCEPTION 'No received goods value is available to match'; END IF;

  IF abs(v_received_value - v_invoice.amount) > 0.01 THEN
    RAISE EXCEPTION 'Three-way match failed: received value % differs from invoice amount % by %',
      v_received_value, v_invoice.amount, abs(v_received_value - v_invoice.amount);
  END IF;

  UPDATE public.vendor_invoices
  SET status = 'matched',
      matched_at = now(),
      matched_by = v_actor_id,
      dispute_reason = NULL
  WHERE id = v_invoice.id;

  RETURN QUERY SELECT v_invoice.id, 'matched'::TEXT, v_received_value,
    v_invoice.amount, round(v_received_value - v_invoice.amount, 2);
END;
$$;

CREATE OR REPLACE FUNCTION public.dispute_vendor_invoice(
  p_invoice_id UUID,
  p_reason TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_invoice public.vendor_invoices%ROWTYPE;
  v_actor_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF length(BTRIM(COALESCE(p_reason, ''))) NOT BETWEEN 8 AND 1000 THEN
    RAISE EXCEPTION 'A dispute reason must contain 8 to 1000 characters';
  END IF;

  SELECT vi.* INTO v_invoice
  FROM public.vendor_invoices vi
  WHERE vi.id = p_invoice_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Vendor invoice not found'; END IF;

  SELECT s.id INTO v_actor_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_invoice.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN RAISE EXCEPTION 'You are not an active member of this invoice business'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id = v_actor_id AND s.role IN ('owner', 'admin', 'manager')) THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can dispute vendor invoices';
  END IF;
  IF v_invoice.status <> 'pending_match' THEN
    RAISE EXCEPTION 'Only pending invoices can be disputed';
  END IF;

  UPDATE public.vendor_invoices
  SET status = 'disputed', dispute_reason = BTRIM(p_reason)
  WHERE id = v_invoice.id;
  RETURN v_invoice.id;
END;
$$;

REVOKE ALL ON FUNCTION public.record_vendor_invoice(UUID, TEXT, NUMERIC, TEXT, DATE, DATE, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.match_vendor_invoice(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.dispute_vendor_invoice(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_vendor_invoice(UUID, TEXT, NUMERIC, TEXT, DATE, DATE, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.match_vendor_invoice(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.dispute_vendor_invoice(UUID, TEXT) TO authenticated;
 THEN
    RAISE EXCEPTION 'Invoice currency must be a three-letter ISO currency code';
  END IF;
  IF p_invoice_date IS NOT NULL AND p_due_date IS NOT NULL
     AND p_due_date < p_invoice_date THEN
    RAISE EXCEPTION 'Invoice due date cannot be earlier than its invoice date';
  END IF;
  IF length(COALESCE(p_notes, '')) > 2000 THEN
    RAISE EXCEPTION 'Invoice notes cannot exceed 2000 characters';
  END IF;

  SELECT po.* INTO v_po
  FROM public.purchase_orders po
  WHERE po.id = p_po_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Purchase order not found'; END IF;

  SELECT s.id INTO v_actor_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_po.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN RAISE EXCEPTION 'You are not an active member of this purchase-order business'; END IF;

  SELECT v.business_id INTO v_vendor_business
  FROM public.vendors v
  WHERE v.id = v_po.vendor_id AND v.is_active = true;
  IF v_vendor_business IS DISTINCT FROM v_po.business_id THEN
    RAISE EXCEPTION 'Purchase-order vendor is inactive or outside this business';
  END IF;

  IF v_po.status NOT IN ('partially_received', 'received') THEN
    RAISE EXCEPTION 'A vendor invoice can only be recorded after goods have been received';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.goods_receipts gr
    JOIN public.goods_receipt_lines grl ON grl.goods_receipt_id = gr.id
    WHERE gr.po_id = v_po.id
      AND gr.business_id = v_po.business_id
  ) THEN
    RAISE EXCEPTION 'No goods-receipt evidence exists for this purchase order';
  END IF;

  IF upper(COALESCE(v_po.currency, 'NGN')) <> upper(BTRIM(p_currency)) THEN
    RAISE EXCEPTION 'Invoice currency must match the purchase order currency';
  END IF;

  -- Serialize supplier-reference checks so concurrent submissions cannot
  -- create the same invoice number twice for one business/vendor pair.
  PERFORM pg_advisory_xact_lock(
    hashtext(v_po.business_id::TEXT),
    hashtext(v_po.vendor_id::TEXT)
  );

  IF EXISTS (
    SELECT 1 FROM public.vendor_invoices vi
    WHERE vi.business_id = v_po.business_id
      AND vi.vendor_id = v_po.vendor_id
      AND lower(BTRIM(vi.invoice_number)) = lower(BTRIM(p_invoice_number))
      AND vi.status <> 'voided'
  ) THEN
    RAISE EXCEPTION 'This vendor invoice number has already been recorded';
  END IF;

  INSERT INTO public.vendor_invoices (
    business_id, po_id, vendor_id, invoice_number, amount, currency,
    invoice_date, due_date, notes, status
  ) VALUES (
    v_po.business_id, v_po.id, v_po.vendor_id, BTRIM(p_invoice_number),
    round(p_amount, 2), upper(BTRIM(p_currency)), p_invoice_date, p_due_date,
    NULLIF(BTRIM(COALESCE(p_notes, '')), ''), 'pending_match'
  )
  RETURNING id INTO v_invoice_id;

  RETURN v_invoice_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.match_vendor_invoice(p_invoice_id UUID)
RETURNS TABLE (invoice_id UUID, status TEXT, received_value NUMERIC, invoice_amount NUMERIC, variance NUMERIC)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_invoice public.vendor_invoices%ROWTYPE;
  v_actor_id UUID;
  v_received_value NUMERIC;
  v_po_vendor UUID;
  v_po_business UUID;
  v_po_currency TEXT;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;

  SELECT vi.* INTO v_invoice
  FROM public.vendor_invoices vi
  WHERE vi.id = p_invoice_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Vendor invoice not found'; END IF;

  SELECT s.id INTO v_actor_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_invoice.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN RAISE EXCEPTION 'You are not an active member of this invoice business'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id = v_actor_id AND s.role IN ('owner', 'admin', 'manager')) THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can match vendor invoices';
  END IF;

  IF v_invoice.status <> 'pending_match' THEN
    RAISE EXCEPTION 'Only pending invoices can be matched';
  END IF;
  IF v_invoice.po_id IS NULL THEN RAISE EXCEPTION 'Invoice is not linked to a purchase order'; END IF;

  SELECT po.vendor_id, po.business_id, upper(COALESCE(po.currency, 'NGN'))
  INTO v_po_vendor, v_po_business, v_po_currency
  FROM public.purchase_orders po
  WHERE po.id = v_invoice.po_id
  FOR UPDATE;

  IF v_po_vendor IS DISTINCT FROM v_invoice.vendor_id
     OR v_po_business IS DISTINCT FROM v_invoice.business_id THEN
    RAISE EXCEPTION 'Invoice, purchase order, vendor and business do not agree';
  END IF;
  IF v_po_currency IS DISTINCT FROM upper(v_invoice.currency) THEN
    RAISE EXCEPTION 'Invoice currency does not match the purchase order';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.purchase_order_items pi
    LEFT JOIN (
      SELECT grl.po_item_id, SUM(grl.quantity_received) AS receipt_quantity
      FROM public.goods_receipt_lines grl
      JOIN public.goods_receipts gr ON gr.id = grl.goods_receipt_id
      WHERE gr.po_id = v_invoice.po_id
        AND gr.business_id = v_invoice.business_id
      GROUP BY grl.po_item_id
    ) received ON received.po_item_id = pi.id
    WHERE pi.po_id = v_invoice.po_id
      AND COALESCE(received.receipt_quantity, 0) <> pi.received_quantity
  ) THEN
    RAISE EXCEPTION 'Goods-receipt evidence does not reconcile with purchase-order received quantities';
  END IF;

  SELECT round(COALESCE(SUM(grl.quantity_received * pi.unit_price), 0), 2)
  INTO v_received_value
  FROM public.goods_receipts gr
  JOIN public.goods_receipt_lines grl ON grl.goods_receipt_id = gr.id
  JOIN public.purchase_order_items pi ON pi.id = grl.po_item_id
  WHERE gr.po_id = v_invoice.po_id
    AND gr.business_id = v_invoice.business_id
    AND pi.po_id = v_invoice.po_id;

  IF v_received_value <= 0 THEN RAISE EXCEPTION 'No received goods value is available to match'; END IF;

  IF abs(v_received_value - v_invoice.amount) > 0.01 THEN
    RAISE EXCEPTION 'Three-way match failed: received value % differs from invoice amount % by %',
      v_received_value, v_invoice.amount, abs(v_received_value - v_invoice.amount);
  END IF;

  UPDATE public.vendor_invoices
  SET status = 'matched',
      matched_at = now(),
      matched_by = v_actor_id,
      dispute_reason = NULL
  WHERE id = v_invoice.id;

  RETURN QUERY SELECT v_invoice.id, 'matched'::TEXT, v_received_value,
    v_invoice.amount, round(v_received_value - v_invoice.amount, 2);
END;
$$;

CREATE OR REPLACE FUNCTION public.dispute_vendor_invoice(
  p_invoice_id UUID,
  p_reason TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_invoice public.vendor_invoices%ROWTYPE;
  v_actor_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF NULLIF(BTRIM(COALESCE(p_reason, '')), '') IS NULL THEN
    RAISE EXCEPTION 'A dispute reason is required';
  END IF;

  SELECT vi.* INTO v_invoice
  FROM public.vendor_invoices vi
  WHERE vi.id = p_invoice_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Vendor invoice not found'; END IF;

  SELECT s.id INTO v_actor_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_invoice.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN RAISE EXCEPTION 'You are not an active member of this invoice business'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id = v_actor_id AND s.role IN ('owner', 'admin', 'manager')) THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can dispute vendor invoices';
  END IF;
  IF v_invoice.status <> 'pending_match' THEN
    RAISE EXCEPTION 'Only pending invoices can be disputed';
  END IF;

  UPDATE public.vendor_invoices
  SET status = 'disputed', dispute_reason = BTRIM(p_reason)
  WHERE id = v_invoice.id;
  RETURN v_invoice.id;
END;
$$;

REVOKE ALL ON FUNCTION public.record_vendor_invoice(UUID, TEXT, NUMERIC, TEXT, DATE, DATE, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.match_vendor_invoice(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.dispute_vendor_invoice(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_vendor_invoice(UUID, TEXT, NUMERIC, TEXT, DATE, DATE, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.match_vendor_invoice(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.dispute_vendor_invoice(UUID, TEXT) TO authenticated;
