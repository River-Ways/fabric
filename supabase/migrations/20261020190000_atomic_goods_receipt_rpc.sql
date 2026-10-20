-- Atomic goods-receipt posting. Header and all lines commit or roll back together.
-- Caller identity and business scope are derived server-side; client-supplied business IDs are not trusted.

CREATE OR REPLACE FUNCTION public.post_goods_receipt(
  p_po_id UUID,
  p_staff_id UUID,
  p_lines JSONB,
  p_notes TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_staff_id UUID;
  v_business_id UUID;
  v_po_business UUID;
  v_receipt_id UUID;
  v_line JSONB;
  v_item_id UUID;
  v_qty NUMERIC;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT s.id, s.business_id
    INTO v_staff_id, v_business_id
    FROM public.staff AS s
   WHERE s.id = p_staff_id
     AND s.user_id = auth.uid()
     AND COALESCE(s.is_active, TRUE) = TRUE;

  IF v_staff_id IS NULL OR v_business_id IS NULL THEN
    RAISE EXCEPTION 'Active business membership required';
  END IF;

  IF p_lines IS NULL OR jsonb_typeof(p_lines) <> 'array' OR jsonb_array_length(p_lines) = 0 THEN
    RAISE EXCEPTION 'At least one receipt line is required';
  END IF;

  SELECT po.business_id
    INTO v_po_business
    FROM public.purchase_orders AS po
   WHERE po.id = p_po_id
   FOR UPDATE;

  IF NOT FOUND OR v_po_business IS DISTINCT FROM v_business_id THEN
    RAISE EXCEPTION 'Purchase order not found in the active business';
  END IF;

  -- Validate payload shape before writing the receipt header.
  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    IF jsonb_typeof(v_line) <> 'object'
       OR NULLIF(v_line->>'po_item_id', '') IS NULL
       OR NULLIF(v_line->>'quantity_received', '') IS NULL THEN
      RAISE EXCEPTION 'Each receipt line requires po_item_id and quantity_received';
    END IF;

    BEGIN
      v_item_id := (v_line->>'po_item_id')::UUID;
      v_qty := (v_line->>'quantity_received')::NUMERIC;
    EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN
      RAISE EXCEPTION 'Invalid receipt line identifier or quantity';
    END;

    IF v_qty <= 0 THEN
      RAISE EXCEPTION 'Received quantities must be greater than zero';
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM public.purchase_order_items AS item
       WHERE item.id = v_item_id AND item.po_id = p_po_id
    ) THEN
      RAISE EXCEPTION 'Receipt line does not belong to the selected purchase order';
    END IF;
  END LOOP;

  INSERT INTO public.goods_receipts (business_id, po_id, received_by, notes)
  VALUES (v_business_id, p_po_id, v_staff_id, p_notes)
  RETURNING id INTO v_receipt_id;

  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    INSERT INTO public.goods_receipt_lines (goods_receipt_id, po_item_id, quantity_received)
    VALUES (
      v_receipt_id,
      (v_line->>'po_item_id')::UUID,
      (v_line->>'quantity_received')::NUMERIC
    );
  END LOOP;

  RETURN v_receipt_id;
END;
$$;

REVOKE ALL ON FUNCTION public.post_goods_receipt(UUID, UUID, JSONB, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.post_goods_receipt(UUID, UUID, JSONB, TEXT) TO authenticated;
