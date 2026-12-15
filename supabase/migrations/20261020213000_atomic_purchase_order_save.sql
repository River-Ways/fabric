-- The legacy trigger used "WHERE po_id = po_id", an ambiguous predicate
-- between the PL/pgSQL variable and the table column. Qualify both sides.
CREATE OR REPLACE FUNCTION public.recalc_po_total()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_target_po_id UUID;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_target_po_id := OLD.po_id;
  ELSE
    v_target_po_id := NEW.po_id;
  END IF;

  IF v_target_po_id IS NOT NULL THEN
    UPDATE public.purchase_orders AS po
       SET total_amount = COALESCE((
         SELECT SUM(item.quantity * item.unit_price)
           FROM public.purchase_order_items AS item
          WHERE item.po_id = v_target_po_id
       ), 0)
     WHERE po.id = v_target_po_id;
  END IF;

  -- Moving a line must also remove its value from the previous order.
  IF TG_OP = 'UPDATE' AND OLD.po_id IS DISTINCT FROM NEW.po_id THEN
    UPDATE public.purchase_orders AS po
       SET total_amount = COALESCE((
         SELECT SUM(item.quantity * item.unit_price)
           FROM public.purchase_order_items AS item
          WHERE item.po_id = OLD.po_id
       ), 0)
     WHERE po.id = OLD.po_id;
  END IF;

  RETURN NULL;
END;
$$;

-- Atomically create or edit a draft purchase order and its line items.
-- Prevent partial headers/line replacement when one client request fails.
CREATE OR REPLACE FUNCTION public.save_draft_purchase_order(
  p_business_id UUID,
  p_staff_id UUID,
  p_po_id UUID,
  p_vendor_id UUID,
  p_expected_date DATE,
  p_notes TEXT,
  p_lines JSONB
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_business_id UUID;
  v_po_id UUID;
  v_po_business UUID;
  v_po_status TEXT;
  v_line JSONB;
  v_product_id UUID;
  v_quantity NUMERIC;
  v_unit_price NUMERIC;
  v_description TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT s.business_id INTO v_business_id
    FROM public.staff AS s
   WHERE s.id = p_staff_id
     AND s.user_id = auth.uid()
     AND COALESCE(s.is_active, TRUE) = TRUE
     AND COALESCE(s.active, TRUE) = TRUE
     AND s.business_id = p_business_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Active membership in the selected business is required';
  END IF;

  IF p_lines IS NULL OR jsonb_typeof(p_lines) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'Purchase-order lines must be a JSON array';
  END IF;
  IF jsonb_array_length(p_lines) = 0 THEN
    RAISE EXCEPTION 'At least one line item is required';
  END IF;
  IF jsonb_array_length(p_lines) > 500 THEN
    RAISE EXCEPTION 'A purchase order cannot contain more than 500 lines';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.vendors v
     WHERE v.id = p_vendor_id
       AND v.business_id = v_business_id
       AND COALESCE(v.is_active, TRUE) = TRUE
  ) THEN
    RAISE EXCEPTION 'Select an active vendor in the current business';
  END IF;

  IF p_po_id IS NOT NULL THEN
    SELECT po.business_id, po.status INTO v_po_business, v_po_status
      FROM public.purchase_orders po
     WHERE po.id = p_po_id
     FOR UPDATE;

    IF NOT FOUND OR v_po_business IS DISTINCT FROM v_business_id THEN
      RAISE EXCEPTION 'Purchase order not found in the active business';
    END IF;
    IF v_po_status IS DISTINCT FROM 'draft' THEN
      RAISE EXCEPTION 'Only draft purchase orders can be edited';
    END IF;
    v_po_id := p_po_id;

    UPDATE public.purchase_orders
       SET vendor_id = p_vendor_id,
           expected_date = p_expected_date,
           notes = p_notes
     WHERE id = v_po_id AND business_id = v_business_id;

    DELETE FROM public.purchase_order_items WHERE po_id = v_po_id;
  ELSE
    INSERT INTO public.purchase_orders (
      business_id, vendor_id, expected_date, notes, created_by, status, po_number
    )
    VALUES (
      v_business_id, p_vendor_id, p_expected_date, p_notes, p_staff_id, 'draft', NULL
    )
    RETURNING id INTO v_po_id;
  END IF;

  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    IF jsonb_typeof(v_line) IS DISTINCT FROM 'object'
       OR NULLIF(btrim(v_line->>'description'), '') IS NULL
       OR NULLIF(v_line->>'quantity', '') IS NULL
       OR NULLIF(v_line->>'unit_price', '') IS NULL THEN
      RAISE EXCEPTION 'Each line requires a description, quantity, and unit price';
    END IF;

    BEGIN
      v_quantity := (v_line->>'quantity')::NUMERIC;
      v_unit_price := (v_line->>'unit_price')::NUMERIC;
      v_product_id := NULLIF(v_line->>'product_id', '')::UUID;
    EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN
      RAISE EXCEPTION 'Invalid product identifier, quantity, or unit price';
    END;

    IF v_quantity <= 0 OR v_quantity::TEXT IN ('NaN', 'Infinity', '-Infinity')
       OR v_unit_price < 0 OR v_unit_price::TEXT IN ('NaN', 'Infinity', '-Infinity') THEN
      RAISE EXCEPTION 'Quantities must be positive and unit prices must be non-negative finite numbers';
    END IF;

    v_description := btrim(v_line->>'description');

    IF v_product_id IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM public.products p
       WHERE p.id = v_product_id AND p.business_id = v_business_id
    ) THEN
      RAISE EXCEPTION 'A selected product does not belong to the active business';
    END IF;

    INSERT INTO public.purchase_order_items (
      po_id, product_id, description, quantity, unit_price
    )
    VALUES (v_po_id, v_product_id, v_description, v_quantity, v_unit_price);
  END LOOP;

  RETURN v_po_id;
END;
$$;

REVOKE ALL ON FUNCTION public.save_draft_purchase_order(UUID, UUID, UUID, UUID, DATE, TEXT, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_draft_purchase_order(UUID, UUID, UUID, UUID, DATE, TEXT, JSONB) TO authenticated;
