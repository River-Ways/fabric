-- Close procurement authorization and receipt-integrity boundaries.
-- Purchase/vendor workflow originally granted every business member FOR ALL
-- access to purchase orders, PO items and goods receipts. The goods-receipt
-- trigger also trusted an item ID without proving it belonged to the receipt's
-- purchase order, allowing a forged receipt line to mutate another PO's item.

-- Purchase orders: view for view-capable roles, create for manager+, mutate
-- existing orders only for owner/admin.
DROP POLICY IF EXISTS po_business_all ON public.purchase_orders;
DROP POLICY IF EXISTS po_business_read ON public.purchase_orders;
DROP POLICY IF EXISTS po_business_create ON public.purchase_orders;
DROP POLICY IF EXISTS po_business_update ON public.purchase_orders;
DROP POLICY IF EXISTS po_business_delete ON public.purchase_orders;

CREATE POLICY po_business_read ON public.purchase_orders
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = purchase_orders.business_id
      AND cs.role IN ('owner','admin','manager','team_lead')
  ));

CREATE POLICY po_business_create ON public.purchase_orders
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = purchase_orders.business_id
      AND (
        cs.role IN ('owner','admin')
        OR (
          cs.role = 'manager'
          AND purchase_orders.created_by = cs.id
          AND purchase_orders.status = 'draft'
        )
      )
  ));

CREATE POLICY po_business_update ON public.purchase_orders
  FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = purchase_orders.business_id
      AND cs.role IN ('owner','admin')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = purchase_orders.business_id
      AND cs.role IN ('owner','admin')
  ));

CREATE POLICY po_business_delete ON public.purchase_orders
  FOR DELETE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = purchase_orders.business_id
      AND cs.role IN ('owner','admin')
  ));

-- PO lines inherit business scope from the parent PO. Managers may add lines
-- while creating an order; only owner/admin may edit or remove existing lines.
DROP POLICY IF EXISTS po_items_business_all ON public.purchase_order_items;
DROP POLICY IF EXISTS po_items_business_read ON public.purchase_order_items;
DROP POLICY IF EXISTS po_items_business_create ON public.purchase_order_items;
DROP POLICY IF EXISTS po_items_business_update ON public.purchase_order_items;
DROP POLICY IF EXISTS po_items_business_delete ON public.purchase_order_items;

CREATE POLICY po_items_business_read ON public.purchase_order_items
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.purchase_orders po
    JOIN public.get_current_staff() cs ON cs.business_id = po.business_id
    WHERE po.id = purchase_order_items.po_id
      AND cs.role IN ('owner','admin','manager','team_lead')
  ));

CREATE POLICY po_items_business_create ON public.purchase_order_items
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.purchase_orders po
    JOIN public.get_current_staff() cs ON cs.business_id = po.business_id
    WHERE po.id = purchase_order_items.po_id
      AND (
        cs.role IN ('owner','admin')
        OR (
          cs.role = 'manager'
          AND po.created_by = cs.id
          AND po.status = 'draft'
        )
      )
      AND (
        purchase_order_items.product_id IS NULL
        OR EXISTS (
          SELECT 1 FROM public.products p
          WHERE p.id = purchase_order_items.product_id
            AND p.business_id = po.business_id
        )
      )
  ));

CREATE POLICY po_items_business_update ON public.purchase_order_items
  FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.purchase_orders po
    JOIN public.get_current_staff() cs ON cs.business_id = po.business_id
    WHERE po.id = purchase_order_items.po_id
      AND cs.role IN ('owner','admin')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.purchase_orders po
    JOIN public.get_current_staff() cs ON cs.business_id = po.business_id
    WHERE po.id = purchase_order_items.po_id
      AND cs.role IN ('owner','admin')
      AND (
        purchase_order_items.product_id IS NULL
        OR EXISTS (
          SELECT 1 FROM public.products p
          WHERE p.id = purchase_order_items.product_id
            AND p.business_id = po.business_id
        )
      )
  ));

CREATE POLICY po_items_business_delete ON public.purchase_order_items
  FOR DELETE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.purchase_orders po
    JOIN public.get_current_staff() cs ON cs.business_id = po.business_id
    WHERE po.id = purchase_order_items.po_id
      AND cs.role IN ('owner','admin')
  ));

-- Goods receipts are append-only operational evidence. Business members with
-- purchasing-create capability may record receipts; existing receipts/lines
-- cannot be rewritten or deleted through PostgREST.
DROP POLICY IF EXISTS gr_business_all ON public.goods_receipts;
DROP POLICY IF EXISTS gr_business_read ON public.goods_receipts;
DROP POLICY IF EXISTS gr_business_create ON public.goods_receipts;

CREATE POLICY gr_business_read ON public.goods_receipts
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = goods_receipts.business_id
      AND cs.role IN ('owner','admin','manager','team_lead')
  ));

CREATE POLICY gr_business_create ON public.goods_receipts
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    JOIN public.purchase_orders po ON po.business_id = cs.business_id
    WHERE po.id = goods_receipts.po_id
      AND goods_receipts.business_id = cs.business_id
      AND cs.role IN ('owner','admin','manager')
      AND (goods_receipts.received_by IS NULL OR goods_receipts.received_by = cs.id)
  ));

DROP POLICY IF EXISTS grl_business_all ON public.goods_receipt_lines;
DROP POLICY IF EXISTS grl_business_read ON public.goods_receipt_lines;
DROP POLICY IF EXISTS grl_business_create ON public.goods_receipt_lines;

CREATE POLICY grl_business_read ON public.goods_receipt_lines
  FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1
    FROM public.goods_receipts gr
    JOIN public.get_current_staff() cs ON cs.business_id = gr.business_id
    WHERE gr.id = goods_receipt_lines.goods_receipt_id
      AND cs.role IN ('owner','admin','manager','team_lead')
  ));

CREATE POLICY grl_business_create ON public.goods_receipt_lines
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1
    FROM public.goods_receipts gr
    JOIN public.get_current_staff() cs ON cs.business_id = gr.business_id
    WHERE gr.id = goods_receipt_lines.goods_receipt_id
      AND cs.role IN ('owner','admin','manager')
  ));


-- The original total trigger used the identifier po_id for both a PL/pgSQL
-- variable and a table column. Qualify the aggregate and recalculate both
-- parents if an owner/admin moves a line between two same-business POs.
CREATE OR REPLACE FUNCTION public.recalc_po_total()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $fn$
DECLARE
  v_new_po_id UUID;
  v_old_po_id UUID;
BEGIN
  IF TG_OP <> 'INSERT' THEN
    v_old_po_id := OLD.po_id;
  END IF;
  IF TG_OP <> 'DELETE' THEN
    v_new_po_id := NEW.po_id;
  END IF;

  IF v_old_po_id IS NOT NULL AND v_old_po_id IS DISTINCT FROM v_new_po_id THEN
    UPDATE public.purchase_orders po
    SET total_amount = COALESCE((
      SELECT SUM(pi.quantity * pi.unit_price)
      FROM public.purchase_order_items pi
      WHERE pi.po_id = v_old_po_id
    ), 0)
    WHERE po.id = v_old_po_id;
  END IF;

  IF v_new_po_id IS NOT NULL THEN
    UPDATE public.purchase_orders po
    SET total_amount = COALESCE((
      SELECT SUM(pi.quantity * pi.unit_price)
      FROM public.purchase_order_items pi
      WHERE pi.po_id = v_new_po_id
    ), 0)
    WHERE po.id = v_new_po_id;
  END IF;

  RETURN NULL;
END;
$fn$;

-- The trigger is the final integrity boundary, including for service_role
-- callers that bypass RLS. It locks the receipt, PO and line, verifies the
-- receipt's PO and business match the referenced item, prevents over-receipt,
-- and applies stock/status changes only after all checks pass.
CREATE OR REPLACE FUNCTION public.apply_goods_receipt()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $fn$
DECLARE
  v_receipt RECORD;
  v_po RECORD;
  v_item RECORD;
  v_actor RECORD;
  v_product_business UUID;
BEGIN
  SELECT gr.id, gr.po_id, gr.business_id
  INTO v_receipt
  FROM public.goods_receipts gr
  WHERE gr.id = NEW.goods_receipt_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Goods receipt not found' USING ERRCODE = '42501';
  END IF;

  SELECT po.id, po.business_id, po.status
  INTO v_po
  FROM public.purchase_orders po
  WHERE po.id = v_receipt.po_id
  FOR UPDATE;

  IF NOT FOUND OR v_po.business_id IS DISTINCT FROM v_receipt.business_id THEN
    RAISE EXCEPTION 'Goods receipt purchase order mismatch' USING ERRCODE = '42501';
  END IF;

  SELECT pi.id, pi.po_id, pi.product_id, pi.quantity, pi.received_quantity
  INTO v_item
  FROM public.purchase_order_items pi
  WHERE pi.id = NEW.po_item_id
  FOR UPDATE;

  IF NOT FOUND
     OR v_item.po_id IS DISTINCT FROM v_receipt.po_id THEN
    RAISE EXCEPTION 'Receipt line does not belong to this purchase order' USING ERRCODE = '42501';
  END IF;

  IF v_po.status IN ('closed','cancelled') THEN
    RAISE EXCEPTION 'Purchase order is not receivable' USING ERRCODE = '22023';
  END IF;

  IF auth.role() IS DISTINCT FROM 'service_role' THEN
    SELECT cs.id, cs.business_id, cs.role
    INTO v_actor
    FROM public.get_current_staff() cs
    WHERE cs.business_id = v_receipt.business_id
      AND cs.role IN ('owner','admin','manager')
    LIMIT 1;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized to record goods receipt' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_item.received_quantity + NEW.quantity_received > v_item.quantity THEN
    RAISE EXCEPTION 'Received quantity exceeds ordered quantity' USING ERRCODE = '23514';
  END IF;

  IF v_item.product_id IS NOT NULL THEN
    SELECT p.business_id
    INTO v_product_business
    FROM public.products p
    WHERE p.id = v_item.product_id
    FOR UPDATE;

    IF NOT FOUND OR v_product_business IS DISTINCT FROM v_receipt.business_id THEN
      RAISE EXCEPTION 'Purchase order product business mismatch' USING ERRCODE = '42501';
    END IF;
  END IF;

  UPDATE public.purchase_order_items
  SET received_quantity = received_quantity + NEW.quantity_received
  WHERE id = NEW.po_item_id
    AND po_id = v_receipt.po_id;

  UPDATE public.purchase_orders po
  SET status = CASE
    WHEN NOT EXISTS (
      SELECT 1
      FROM public.purchase_order_items it
      WHERE it.po_id = v_po.id
        AND it.received_quantity < it.quantity
    ) THEN 'received'
    ELSE 'partially_received'
  END
  WHERE po.id = v_po.id
    AND po.business_id = v_receipt.business_id
    AND po.status NOT IN ('closed','cancelled');

  IF v_item.product_id IS NOT NULL THEN
    UPDATE public.products
    SET stock = COALESCE(stock, 0) + NEW.quantity_received::INTEGER
    WHERE id = v_item.product_id
      AND business_id = v_receipt.business_id;
  END IF;

  RETURN NEW;
END;
$fn$;
