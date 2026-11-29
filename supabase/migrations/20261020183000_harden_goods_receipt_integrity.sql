-- Harden purchase receipt posting at the database boundary.
-- Forward-only fix: 045_purchase_vendor_workflow.sql may already be applied.
-- No data changes are performed by this migration.

CREATE OR REPLACE FUNCTION public.recalc_po_total()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_target_po UUID;
BEGIN
  IF TG_OP = 'DELETE' THEN
    v_target_po := OLD.po_id;
  ELSE
    v_target_po := NEW.po_id;
  END IF;

  IF v_target_po IS NULL THEN
    RETURN NULL;
  END IF;

  UPDATE public.purchase_orders AS po
     SET total_amount = COALESCE((
       SELECT SUM(item.quantity * item.unit_price)
         FROM public.purchase_order_items AS item
        WHERE item.po_id = v_target_po
     ), 0)
   WHERE po.id = v_target_po;

  -- If a line moved between POs, refresh the previous PO as well.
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

CREATE OR REPLACE FUNCTION public.apply_goods_receipt()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_receipt_po UUID;
  v_receipt_business UUID;
  v_po_business UUID;
  v_po_status TEXT;
  v_item_po UUID;
  v_quantity NUMERIC;
  v_received NUMERIC;
  v_product UUID;
  v_received_by UUID;
BEGIN
  -- Lock the receipt, PO and line while validating so parallel receipts cannot
  -- over-receive a line or race the status calculation.
  SELECT gr.po_id,
         gr.business_id,
         po.business_id,
         po.status,
         item.po_id,
         item.quantity,
         item.received_quantity,
         item.product_id,
         gr.received_by
    INTO v_receipt_po,
         v_receipt_business,
         v_po_business,
         v_po_status,
         v_item_po,
         v_quantity,
         v_received,
         v_product,
         v_received_by
    FROM public.goods_receipts AS gr
    JOIN public.purchase_orders AS po ON po.id = gr.po_id
    JOIN public.purchase_order_items AS item ON item.id = NEW.po_item_id
   WHERE gr.id = NEW.goods_receipt_id
   FOR UPDATE OF gr, po, item;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Goods receipt, purchase order, or purchase-order line was not found';
  END IF;

  IF v_receipt_business IS DISTINCT FROM v_po_business
     OR v_receipt_po IS DISTINCT FROM v_item_po THEN
    RAISE EXCEPTION 'Goods receipt line must reference a purchase-order line from the same business and order';
  END IF;

  -- Enforce this at the trigger boundary too: callers may insert receipt lines
  -- directly, bypassing the atomic RPC, so closed/cancelled orders must never
  -- receive stock or received-quantity updates through that route.
  IF v_po_status IN ('closed', 'cancelled') THEN
    RAISE EXCEPTION 'Cannot receive goods against a closed or cancelled purchase order';
  END IF;

  IF NEW.quantity_received <= 0 OR v_received + NEW.quantity_received > v_quantity THEN
    RAISE EXCEPTION 'Received quantity exceeds the outstanding purchase-order quantity';
  END IF;

  -- `products.stock` and `stock_movements.change` are INTEGER in the current
  -- schema. Reject fractional product receipts instead of silently rounding
  -- stock while recording a different received quantity on the PO line.
  -- Fractional inventory requires a separately reviewed numeric-stock migration.
  IF v_product IS NOT NULL AND NEW.quantity_received <> trunc(NEW.quantity_received) THEN
    RAISE EXCEPTION 'Fractional product receipts are not supported by the current integer stock model';
  END IF;

  UPDATE public.purchase_order_items AS item
     SET received_quantity = item.received_quantity + NEW.quantity_received
   WHERE item.id = NEW.po_item_id
     AND item.po_id = v_receipt_po
     AND item.received_quantity + NEW.quantity_received <= item.quantity;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Could not safely apply goods receipt quantity';
  END IF;

  UPDATE public.purchase_orders AS po
     SET status = CASE
       WHEN NOT EXISTS (
         SELECT 1
           FROM public.purchase_order_items AS item
          WHERE item.po_id = v_receipt_po
            AND item.received_quantity < item.quantity
       ) THEN 'received'
       ELSE 'partially_received'
     END
   WHERE po.id = v_receipt_po
     AND po.business_id = v_receipt_business
     AND po.status NOT IN ('closed', 'cancelled');

  -- Products are business-owned. Do not allow a receipt to change another
  -- business's stock even if a malformed product reference reaches this trigger.
  IF v_product IS NOT NULL THEN
    UPDATE public.products AS product
       SET stock = COALESCE(product.stock, 0) + NEW.quantity_received::INTEGER
     WHERE product.id = v_product
       AND product.business_id = v_receipt_business;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Receipt product does not belong to the purchase-order business';
    END IF;

    -- Keep the inventory movement ledger aligned with the product balance.
    -- This insert shares the receipt transaction, so it rolls back with stock
    -- and received_quantity if any later operation fails.
    INSERT INTO public.stock_movements (business_id, product_id, change, reason, staff_id)
    VALUES (
      v_receipt_business,
      v_product,
      NEW.quantity_received::INTEGER,
      'Purchase order goods receipt ' || NEW.goods_receipt_id::TEXT,
      v_received_by
    );
  END IF;

  RETURN NEW;
END;
$$;

-- Trigger functions are internal implementation details, not callable RPCs.
REVOKE ALL ON FUNCTION public.apply_goods_receipt() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.recalc_po_total() FROM PUBLIC, anon, authenticated;

-- Receipt rows are accounting/inventory history. The apply trigger only
-- processes INSERT; allowing UPDATE/DELETE would otherwise leave received
-- quantities, product stock and stock_movements unreconciled. Keep receipts
-- append-only until a separately reviewed reversal workflow exists.
CREATE OR REPLACE FUNCTION public.reject_goods_receipt_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $receipt_guard$
BEGIN
  -- Preserve the existing ON DELETE SET NULL contract for staff accounts:
  -- the actor reference may be cleared, but no receipt business data can change.
  IF TG_TABLE_NAME = 'goods_receipts' AND TG_OP = 'UPDATE' THEN
    IF OLD.received_by IS NOT NULL
       AND NEW.received_by IS NULL
       AND (to_jsonb(NEW) - 'received_by') = (to_jsonb(OLD) - 'received_by') THEN
      RETURN NEW;
    END IF;
  END IF;

  RAISE EXCEPTION 'Goods receipt history is immutable; use a reviewed reversal workflow';
END;
$receipt_guard$;

DROP TRIGGER IF EXISTS goods_receipt_lines_immutable ON public.goods_receipt_lines;
CREATE TRIGGER goods_receipt_lines_immutable
  BEFORE UPDATE OR DELETE ON public.goods_receipt_lines
  FOR EACH ROW EXECUTE FUNCTION public.reject_goods_receipt_mutation();

DROP TRIGGER IF EXISTS goods_receipts_immutable ON public.goods_receipts;
CREATE TRIGGER goods_receipts_immutable
  BEFORE UPDATE OR DELETE ON public.goods_receipts
  FOR EACH ROW EXECUTE FUNCTION public.reject_goods_receipt_mutation();

REVOKE ALL ON FUNCTION public.reject_goods_receipt_mutation() FROM PUBLIC, anon, authenticated;

