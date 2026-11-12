-- The existing PO total trigger used an unqualified po_id = po_id predicate.
-- Qualify the line-item column and recalculate both parents on an item move.
CREATE OR REPLACE FUNCTION public.recalc_po_total()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_new_po_id UUID;
  v_old_po_id UUID;
BEGIN
  IF TG_OP <> 'DELETE' THEN
    v_new_po_id := NEW.po_id;
  END IF;
  IF TG_OP <> 'INSERT' THEN
    v_old_po_id := OLD.po_id;
  END IF;

  UPDATE public.purchase_orders po
  SET total_amount = COALESCE((
    SELECT SUM(poi.quantity * poi.unit_price)
    FROM public.purchase_order_items poi
    WHERE poi.po_id = po.id
  ), 0)
  WHERE po.id = v_new_po_id OR po.id = v_old_po_id;

  RETURN NULL;
END;
$$;

-- Awarding a vendor quote must produce a usable draft PO atomically.
-- This does not send the PO or authorize payment.

CREATE OR REPLACE FUNCTION public.award_rfq_create_purchase_order(p_rfq_id UUID)
RETURNS TABLE (purchase_order_id UUID, purchase_order_number TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_rfq public.rfqs%ROWTYPE;
  v_actor RECORD;
  v_vendor public.vendors%ROWTYPE;
  v_po public.purchase_orders%ROWTYPE;
  v_line_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT r.* INTO v_rfq
  FROM public.rfqs r
  WHERE r.id = p_rfq_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'RFQ not found';
  END IF;

  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_rfq.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;

  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'You are not a member of this RFQ business';
  END IF;

  IF v_rfq.status <> 'responded' THEN
    RAISE EXCEPTION 'RFQ is no longer awaiting an award';
  END IF;

  IF v_rfq.vendor_id IS NULL THEN
    RAISE EXCEPTION 'RFQ has no linked vendor; assign a vendor before awarding';
  END IF;

  SELECT v.* INTO v_vendor
  FROM public.vendors v
  WHERE v.id = v_rfq.vendor_id
    AND v.business_id = v_rfq.business_id
    AND COALESCE(v.is_active, true) = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'RFQ vendor is unavailable in this business';
  END IF;

  SELECT COUNT(*) INTO v_line_count
  FROM public.rfq_line_items li
  WHERE li.rfq_id = v_rfq.id;

  IF v_line_count = 0 THEN
    RAISE EXCEPTION 'RFQ has no quoted line items; a purchase order cannot be created';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.rfq_line_items li
    WHERE li.rfq_id = v_rfq.id
      AND (li.quantity IS NULL OR li.quantity <= 0 OR li.unit_price IS NULL OR li.unit_price < 0)
  ) THEN
    RAISE EXCEPTION 'RFQ contains an invalid quoted line item';
  END IF;

  INSERT INTO public.purchase_orders (
    business_id, vendor_id, requisition_id, po_number, status,
    total_amount, currency, created_by, notes
  ) VALUES (
    v_rfq.business_id, v_rfq.vendor_id, v_rfq.request_id, '',
    'draft', 0, COALESCE(NULLIF(v_rfq.currency, ''), 'NGN'), v_actor.id,
    CONCAT('Created from awarded RFQ ', v_rfq.id::TEXT,
      CASE WHEN NULLIF(BTRIM(COALESCE(v_rfq.notes, '')), '') IS NULL THEN '' ELSE E'\n' || BTRIM(v_rfq.notes) END)
  )
  RETURNING * INTO v_po;

  INSERT INTO public.purchase_order_items (po_id, description, quantity, unit_price)
  SELECT v_po.id, li.description, li.quantity, li.unit_price
  FROM public.rfq_line_items li
  WHERE li.rfq_id = v_rfq.id
  ORDER BY li.id;

  UPDATE public.rfqs
  SET status = 'awarded', updated_at = NOW()
  WHERE id = v_rfq.id AND status = 'responded';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'RFQ changed before the award could be committed';
  END IF;

  RETURN QUERY SELECT v_po.id, v_po.po_number;
END;
$$;

REVOKE ALL ON FUNCTION public.award_rfq_create_purchase_order(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.award_rfq_create_purchase_order(UUID) TO authenticated;
