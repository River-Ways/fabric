-- Purchase-order item references must stay inside the PO's business. Without
-- this, a receipt trigger could increment another tenant's products.stock.
CREATE OR REPLACE FUNCTION public.validate_purchase_order_item_business()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
BEGIN
  SELECT po.business_id INTO v_business_id
  FROM public.purchase_orders po
  WHERE po.id = NEW.po_id
  FOR KEY SHARE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Purchase order not found';
  END IF;

  IF NEW.product_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.products p
    WHERE p.id = NEW.product_id
      AND p.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Purchase-order product does not belong to the purchase-order business';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS po_item_business_guard ON public.purchase_order_items;
CREATE TRIGGER po_item_business_guard
  BEFORE INSERT OR UPDATE OF po_id, product_id ON public.purchase_order_items
  FOR EACH ROW EXECUTE FUNCTION public.validate_purchase_order_item_business();

-- Receipt records are audit evidence. Authenticated clients may read them
-- within an active business, but all writes must go through record_goods_receipt.
DROP POLICY IF EXISTS "gr_business_all" ON public.goods_receipts;
DROP POLICY IF EXISTS "grl_business_all" ON public.goods_receipt_lines;

CREATE POLICY "gr_business_select_active_member"
  ON public.goods_receipts FOR SELECT
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = goods_receipts.business_id
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ));

CREATE POLICY "grl_business_select_active_member"
  ON public.goods_receipt_lines FOR SELECT
  USING (EXISTS (
    SELECT 1
    FROM public.goods_receipts gr
    JOIN public.staff s ON s.business_id = gr.business_id
    WHERE gr.id = goods_receipt_lines.goods_receipt_id
      AND s.user_id = auth.uid()
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ));

REVOKE INSERT, UPDATE, DELETE ON public.goods_receipts FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.goods_receipt_lines FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.goods_receipts, public.goods_receipt_lines TO authenticated;

-- Goods receipts are an inventory-affecting workflow: header, lines, PO quantities,
-- and product stock must commit together. Also reject over-receipt at the DB layer.

CREATE OR REPLACE FUNCTION public.validate_goods_receipt_line()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_po_id UUID;
  v_business_id UUID;
  v_po_status TEXT;
  v_line_po_id UUID;
  v_ordered NUMERIC;
  v_received NUMERIC;
  v_product_id UUID;
BEGIN
  SELECT gr.po_id, gr.business_id, po.status
  INTO v_po_id, v_business_id, v_po_status
  FROM public.goods_receipts gr
  JOIN public.purchase_orders po ON po.id = gr.po_id
  WHERE gr.id = NEW.goods_receipt_id
  FOR UPDATE OF po;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Goods receipt or purchase order not found';
  END IF;

  SELECT pi.po_id, pi.quantity, pi.received_quantity, pi.product_id
  INTO v_line_po_id, v_ordered, v_received, v_product_id
  FROM public.purchase_order_items pi
  WHERE pi.id = NEW.po_item_id
  FOR UPDATE;

  IF NOT FOUND OR v_line_po_id <> v_po_id THEN
    RAISE EXCEPTION 'Receipt line does not belong to the selected purchase order';
  END IF;

  IF v_business_id <> (SELECT po.business_id FROM public.purchase_orders po WHERE po.id = v_po_id) THEN
    RAISE EXCEPTION 'Goods receipt business does not match its purchase order';
  END IF;

  IF v_product_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.products p
    WHERE p.id = v_product_id
      AND p.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Stock-tracked product does not belong to the goods-receipt business';
  END IF;

  IF v_po_status NOT IN ('sent', 'acknowledged', 'partially_received') THEN
    RAISE EXCEPTION 'Purchase order is not open for receiving';
  END IF;

  IF NEW.quantity_received IS NULL OR NEW.quantity_received <= 0
     OR NEW.quantity_received > (v_ordered - v_received) THEN
    RAISE EXCEPTION 'Received quantity must be positive and cannot exceed the outstanding quantity';
  END IF;

  -- products.stock is INTEGER. Never silently truncate a fractional receipt
  -- into a different on-hand quantity.
  IF v_product_id IS NOT NULL AND NEW.quantity_received <> TRUNC(NEW.quantity_received) THEN
    RAISE EXCEPTION 'Stock-tracked product receipts must use whole units';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS gr_validate_line ON public.goods_receipt_lines;
CREATE TRIGGER gr_validate_line
  BEFORE INSERT ON public.goods_receipt_lines
  FOR EACH ROW EXECUTE FUNCTION public.validate_goods_receipt_line();

-- A receipt submission must be safe to retry after a network timeout.
ALTER TABLE public.goods_receipts
  ADD COLUMN IF NOT EXISTS idempotency_key UUID,
  ADD COLUMN IF NOT EXISTS request_fingerprint TEXT;

CREATE UNIQUE INDEX IF NOT EXISTS idx_goods_receipts_business_idempotency
  ON public.goods_receipts(business_id, idempotency_key)
  WHERE idempotency_key IS NOT NULL;

DROP FUNCTION IF EXISTS public.record_goods_receipt(UUID, JSONB, TEXT);

CREATE OR REPLACE FUNCTION public.record_goods_receipt(
  p_po_id UUID,
  p_lines JSONB,
  p_notes TEXT,
  p_idempotency_key UUID
)
RETURNS TABLE (goods_receipt_id UUID, purchase_order_status TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_po public.purchase_orders%ROWTYPE;
  v_actor RECORD;
  v_receipt_id UUID;
  v_existing_receipt_id UUID;
  v_existing_fingerprint TEXT;
  v_request_fingerprint TEXT;
  v_line_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_lines IS NULL OR jsonb_typeof(p_lines) <> 'array' THEN
    RAISE EXCEPTION 'Receipt lines must be provided as an array';
  END IF;
  IF jsonb_array_length(p_lines) = 0 THEN
    RAISE EXCEPTION 'Enter a received quantity for at least one line';
  END IF;

  SELECT po.* INTO v_po
  FROM public.purchase_orders po
  WHERE po.id = p_po_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Purchase order not found';
  END IF;

  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_po.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;

  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'You are not an active member of this purchase-order business';
  END IF;

  IF p_idempotency_key IS NULL THEN
    RAISE EXCEPTION 'A receipt request key is required';
  END IF;

  v_request_fingerprint := md5(jsonb_build_object(
    'po_id', v_po.id,
    'lines', p_lines,
    'notes', NULLIF(BTRIM(COALESCE(p_notes, '')), '')
  )::TEXT);

  PERFORM pg_advisory_xact_lock(
    hashtext(v_po.business_id::TEXT),
    hashtext(p_idempotency_key::TEXT)
  );

  SELECT gr.id, gr.request_fingerprint
  INTO v_existing_receipt_id, v_existing_fingerprint
  FROM public.goods_receipts gr
  WHERE gr.business_id = v_po.business_id
    AND gr.idempotency_key = p_idempotency_key
  FOR UPDATE;

  IF v_existing_receipt_id IS NOT NULL THEN
    IF v_existing_fingerprint IS DISTINCT FROM v_request_fingerprint THEN
      RAISE EXCEPTION 'This receipt request key was already used with different details; refresh and start a new receipt';
    END IF;
    RETURN QUERY SELECT v_existing_receipt_id, v_po.status;
    RETURN;
  END IF;

  IF v_po.status NOT IN ('sent', 'acknowledged', 'partially_received') THEN
    RAISE EXCEPTION 'Purchase order is not open for receiving';
  END IF;

  SELECT COUNT(*) INTO v_line_count
  FROM jsonb_to_recordset(p_lines) AS x(po_item_id UUID, quantity_received NUMERIC);

  IF v_line_count = 0 THEN
    RAISE EXCEPTION 'Receipt lines are empty';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_lines) AS x(po_item_id UUID, quantity_received NUMERIC)
    GROUP BY x.po_item_id
    HAVING COUNT(*) > 1
  ) THEN
    RAISE EXCEPTION 'Each purchase-order line may appear only once per receipt';
  END IF;

  -- Lock all requested PO lines in deterministic order before checking the
  -- remaining quantities, preventing concurrent receipts from over-receiving.
  PERFORM pi.id
  FROM public.purchase_order_items pi
  JOIN jsonb_to_recordset(p_lines) AS x(po_item_id UUID, quantity_received NUMERIC)
    ON x.po_item_id = pi.id
  WHERE pi.po_id = v_po.id
  ORDER BY pi.id
  FOR UPDATE OF pi;

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_lines) AS x(po_item_id UUID, quantity_received NUMERIC)
    LEFT JOIN public.purchase_order_items pi ON pi.id = x.po_item_id
    WHERE pi.id IS NULL
       OR pi.po_id <> v_po.id
       OR x.quantity_received IS NULL
       OR x.quantity_received <= 0
       OR x.quantity_received > (pi.quantity - pi.received_quantity)
  ) THEN
    RAISE EXCEPTION 'One or more receipt quantities are invalid, out of scope, or exceed the outstanding quantity';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_lines) AS x(po_item_id UUID, quantity_received NUMERIC)
    JOIN public.purchase_order_items pi ON pi.id = x.po_item_id
    WHERE pi.po_id = v_po.id
      AND pi.product_id IS NOT NULL
      AND x.quantity_received <> TRUNC(x.quantity_received)
  ) THEN
    RAISE EXCEPTION 'Stock-tracked product receipts must use whole units';
  END IF;

  INSERT INTO public.goods_receipts (
    po_id, business_id, received_by, notes, idempotency_key, request_fingerprint
  )
  VALUES (
    v_po.id, v_po.business_id, v_actor.id,
    NULLIF(BTRIM(COALESCE(p_notes, '')), ''),
    p_idempotency_key, v_request_fingerprint
  )
  RETURNING id INTO v_receipt_id;

  INSERT INTO public.goods_receipt_lines (goods_receipt_id, po_item_id, quantity_received)
  SELECT v_receipt_id, x.po_item_id, x.quantity_received
  FROM jsonb_to_recordset(p_lines) AS x(po_item_id UUID, quantity_received NUMERIC)
  ORDER BY x.po_item_id;

  RETURN QUERY
  SELECT v_receipt_id, po.status
  FROM public.purchase_orders po
  WHERE po.id = v_po.id;
END;
$$;

REVOKE ALL ON FUNCTION public.record_goods_receipt(UUID, JSONB, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_goods_receipt(UUID, JSONB, TEXT, UUID) TO authenticated;
