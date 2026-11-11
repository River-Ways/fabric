-- Purchase-order creation/editing must not leave orphaned headers or empty
-- drafts after a line-write failure. All draft changes commit atomically.
CREATE OR REPLACE FUNCTION public.guard_purchase_order_vendor_business()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.vendors v
    WHERE v.id = NEW.vendor_id
      AND v.business_id = NEW.business_id
      AND v.is_active = true
  ) THEN
    RAISE EXCEPTION 'Purchase-order vendor must be active in the same business';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS po_vendor_business_guard ON public.purchase_orders;
CREATE TRIGGER po_vendor_business_guard
  BEFORE INSERT OR UPDATE OF vendor_id, business_id ON public.purchase_orders
  FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_order_vendor_business();

CREATE OR REPLACE FUNCTION public.save_purchase_order_draft(
  p_po_id UUID,
  p_business_id UUID,
  p_vendor_id UUID,
  p_expected_date DATE,
  p_notes TEXT,
  p_lines JSONB
)
RETURNS TABLE (purchase_order_id UUID, purchase_order_number TEXT, total_amount NUMERIC)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor RECORD;
  v_business_id UUID;
  v_po public.purchase_orders%ROWTYPE;
  v_po_id UUID;
  v_line_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;

  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;

  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'An active membership in the selected business is required'; END IF;
  v_business_id := p_business_id;

  IF NOT EXISTS (
    SELECT 1 FROM public.vendors v
    WHERE v.id = p_vendor_id
      AND v.business_id = v_business_id
      AND v.is_active = true
  ) THEN
    RAISE EXCEPTION 'Select an active vendor from the current business';
  END IF;

  IF p_lines IS NULL OR jsonb_typeof(p_lines) <> 'array' OR jsonb_array_length(p_lines) = 0 THEN
    RAISE EXCEPTION 'A purchase order requires at least one line item';
  END IF;

  SELECT COUNT(*) INTO v_line_count
  FROM jsonb_to_recordset(p_lines) AS x(
    product_id UUID, description TEXT, quantity NUMERIC, unit_price NUMERIC
  );

  IF v_line_count = 0 OR EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_lines) AS x(
      product_id UUID, description TEXT, quantity NUMERIC, unit_price NUMERIC
    )
    WHERE NULLIF(BTRIM(COALESCE(x.description, '')), '') IS NULL
       OR x.quantity IS NULL OR x.quantity <= 0
       OR x.unit_price IS NULL OR x.unit_price < 0
  ) THEN
    RAISE EXCEPTION 'Each purchase-order line needs a description, positive quantity and non-negative unit price';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_lines) AS x(
      product_id UUID, description TEXT, quantity NUMERIC, unit_price NUMERIC
    )
    JOIN public.products p ON p.id = x.product_id
    WHERE p.business_id <> v_business_id
  ) THEN
    RAISE EXCEPTION 'Every selected product must belong to the current business';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_lines) AS x(
      product_id UUID, description TEXT, quantity NUMERIC, unit_price NUMERIC
    )
    WHERE x.product_id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM public.products p WHERE p.id = x.product_id AND p.business_id = v_business_id)
  ) THEN
    RAISE EXCEPTION 'One or more selected products are unavailable in the current business';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_to_recordset(p_lines) AS x(
      product_id UUID, description TEXT, quantity NUMERIC, unit_price NUMERIC
    )
    WHERE x.product_id IS NOT NULL
      AND x.quantity <> TRUNC(x.quantity)
  ) THEN
    RAISE EXCEPTION 'Stock-tracked product order quantities must use whole units';
  END IF;

  IF p_po_id IS NULL THEN
    INSERT INTO public.purchase_orders (
      business_id, vendor_id, expected_date, notes, created_by, status
    ) VALUES (
      v_business_id, p_vendor_id, p_expected_date,
      NULLIF(BTRIM(COALESCE(p_notes, '')), ''), v_actor.id, 'draft'
    )
    RETURNING * INTO v_po;
    v_po_id := v_po.id;
  ELSE
    SELECT po.* INTO v_po
    FROM public.purchase_orders po
    WHERE po.id = p_po_id
      AND po.business_id = v_business_id
    FOR UPDATE;

    IF NOT FOUND THEN RAISE EXCEPTION 'Purchase order not found in the active business'; END IF;
    IF v_po.status <> 'draft' THEN RAISE EXCEPTION 'Only draft purchase orders can be edited'; END IF;

    UPDATE public.purchase_orders
    SET vendor_id = p_vendor_id,
        expected_date = p_expected_date,
        notes = NULLIF(BTRIM(COALESCE(p_notes, '')), '')
    WHERE id = v_po.id;

    DELETE FROM public.purchase_order_items WHERE po_id = v_po.id;
    v_po_id := v_po.id;
  END IF;

  INSERT INTO public.purchase_order_items (
    po_id, product_id, description, quantity, unit_price
  )
  SELECT
    v_po_id, x.product_id, BTRIM(x.description), x.quantity, x.unit_price
  FROM jsonb_to_recordset(p_lines) AS x(
    product_id UUID, description TEXT, quantity NUMERIC, unit_price NUMERIC
  );

  RETURN QUERY
  SELECT po.id, po.po_number, po.total_amount
  FROM public.purchase_orders po
  WHERE po.id = v_po_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.transition_purchase_order(
  p_po_id UUID,
  p_new_status TEXT
)
RETURNS TABLE (purchase_order_id UUID, purchase_order_number TEXT, status TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_po public.purchase_orders%ROWTYPE;
  v_actor RECORD;
  v_item_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;

  SELECT po.* INTO v_po
  FROM public.purchase_orders po
  WHERE po.id = p_po_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Purchase order not found'; END IF;

  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_po.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'You are not an active member of this purchase-order business'; END IF;
  IF COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can change purchase-order status';
  END IF;

  IF p_new_status = 'sent' THEN
    IF v_po.status <> 'draft' THEN RAISE EXCEPTION 'Only draft purchase orders can be marked sent'; END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.vendors v
      WHERE v.id = v_po.vendor_id AND v.business_id = v_po.business_id AND v.is_active = true
    ) THEN RAISE EXCEPTION 'The purchase-order vendor is no longer active in this business'; END IF;
    SELECT COUNT(*) INTO v_item_count FROM public.purchase_order_items pi WHERE pi.po_id = v_po.id;
    IF v_item_count = 0 THEN RAISE EXCEPTION 'A purchase order needs line items before it can be marked sent'; END IF;
  ELSIF p_new_status = 'closed' THEN
    IF v_po.status <> 'received' THEN RAISE EXCEPTION 'Only fully received purchase orders can be closed'; END IF;
    IF EXISTS (
      SELECT 1 FROM public.purchase_order_items pi
      WHERE pi.po_id = v_po.id AND pi.received_quantity < pi.quantity
    ) THEN RAISE EXCEPTION 'All purchase-order quantities must be received before closing'; END IF;
  ELSIF p_new_status = 'cancelled' THEN
    IF v_po.status <> 'draft' THEN RAISE EXCEPTION 'Only draft purchase orders can be cancelled during approval'; END IF;
  ELSE
    RAISE EXCEPTION 'Unsupported purchase-order status transition';
  END IF;

  UPDATE public.purchase_orders
  SET status = p_new_status
  WHERE id = v_po.id;

  RETURN QUERY SELECT po.id, po.po_number, po.status
  FROM public.purchase_orders po WHERE po.id = v_po.id;
END;
$$;

REVOKE ALL ON FUNCTION public.save_purchase_order_draft(UUID, UUID, UUID, DATE, TEXT, JSONB) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.transition_purchase_order(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_purchase_order_draft(UUID, UUID, UUID, DATE, TEXT, JSONB) TO authenticated;
GRANT EXECUTE ON FUNCTION public.transition_purchase_order(UUID, TEXT) TO authenticated;
-- Keep purchase-order and line-item writes behind the atomic, validated RPCs.
-- The authenticated UI may read records and delete a draft header; FK cascades
-- remove its lines. All creates/edits/status transitions use the functions above.
REVOKE INSERT, UPDATE ON public.purchase_orders FROM PUBLIC, anon, authenticated;
GRANT SELECT, DELETE ON public.purchase_orders TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.purchase_order_items FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.purchase_order_items TO authenticated;

CREATE OR REPLACE FUNCTION public.guard_purchase_order_delete()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = OLD.business_id
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ) THEN
    RAISE EXCEPTION 'You are not an active member of this purchase-order business';
  END IF;
  IF OLD.status <> 'draft' THEN
    RAISE EXCEPTION 'Only draft purchase orders can be deleted';
  END IF;
  RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS po_delete_draft_only ON public.purchase_orders;
CREATE TRIGGER po_delete_draft_only
  BEFORE DELETE ON public.purchase_orders
  FOR EACH ROW EXECUTE FUNCTION public.guard_purchase_order_delete();


-- Replace scalar get_current_staff() RLS checks with explicit active membership
-- predicates. A user may be a member of multiple businesses.
DROP POLICY IF EXISTS "po_business_all" ON public.purchase_orders;
CREATE POLICY "po_business_select_active_member"
  ON public.purchase_orders FOR SELECT
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = purchase_orders.business_id
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ));
CREATE POLICY "po_business_delete_draft_member"
  ON public.purchase_orders FOR DELETE
  USING (
    purchase_orders.status = 'draft'
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.user_id = auth.uid()
        AND s.business_id = purchase_orders.business_id
        AND COALESCE(s.active, true) = true
        AND COALESCE(s.is_active, true) = true
    )
  );

DROP POLICY IF EXISTS "po_items_business_all" ON public.purchase_order_items;
CREATE POLICY "po_items_business_select_active_member"
  ON public.purchase_order_items FOR SELECT
  USING (EXISTS (
    SELECT 1
    FROM public.purchase_orders po
    JOIN public.staff s ON s.business_id = po.business_id
    WHERE po.id = purchase_order_items.po_id
      AND s.user_id = auth.uid()
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ));

DROP POLICY IF EXISTS "vendors_business_all" ON public.vendors;
DROP POLICY IF EXISTS "vendors_business_active_member" ON public.vendors;
CREATE POLICY "vendors_business_select_active_member"
  ON public.vendors FOR SELECT
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = vendors.business_id
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ));
CREATE POLICY "vendors_business_manage_finance"
  ON public.vendors FOR ALL
  USING (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = vendors.business_id
      AND s.role IN ('owner', 'admin', 'manager')
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = vendors.business_id
      AND s.role IN ('owner', 'admin', 'manager')
      AND COALESCE(s.active, true) = true
      AND COALESCE(s.is_active, true) = true
  ));

