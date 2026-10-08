-- 20261008120000_repair_inventory_low_field_resolution.sql
--
-- Repairs emit_inventory_low, whose COALESCE fallback chain named columns that
-- do not exist on the table its trigger fires on. plpgsql resolves a record
-- field at execution time, and COALESCE evaluates every argument, so the
-- absent columns were resolved on EVERY write — including when the value being
-- read was already non-NULL.
--
-- IMPACT (verified on a fresh postgres:15 replay of the full chain):
--   INSERT INTO products (...) -> ERROR: column "quantity" not found in data type products
-- Every product creation failed, which in turn blocks inventory, purchase-order
-- goods receipt, and the InventoryLow event that depends on a product existing.
-- The trigger is attached to products for both INSERT and UPDATE, so no product
-- row could be created or amended.
--
-- ROOT CAUSE
-- The function tried to serve two stock models at once by naming the columns of
-- both — products.stock / products.low_stock_threshold and inventory.quantity /
-- inventory.reorder_level / inventory.reorder_point. A single COALESCE cannot do
-- that: it is compiled once and every referenced field must exist on the record
-- it is applied to.
--
-- FIX
-- Branch on TG_TABLE_NAME so only the taken branch's fields are ever resolved.
-- This is the pattern already used correctly by emit_payment_received in the
-- same migration set, so the repair follows the existing in-repo convention
-- rather than inventing one. The intent — support both stock models — is kept;
-- the two models are simply read in separate branches.
--
-- DELIBERATELY NOT DONE: adding quantity / reorder_level / reorder_point to
-- products. products.stock is the canonical on-hand quantity and
-- products.low_stock_threshold the canonical threshold. Adding a second column
-- for the same fact would create two representations that can disagree, which is
-- the defect class the constitution forbids. The fix reads the canonical columns.
--
-- NOTE ON search_path: this function deliberately does NOT set `search_path = ''`,
-- even though that is the usual hardening for a SECURITY DEFINER function. The
-- setting is INHERITED by nested calls, and emit_business_event references
-- business_events unqualified. Pinning an empty search_path here therefore breaks
-- the nested insert with `relation "business_events" does not exist`, which was
-- observed during verification. The original definition also left it unset. The
-- function is safe without it: every table it touches is schema-qualified, and the
-- nested call is itself membership-guarded.
--
-- Idempotent (CREATE OR REPLACE) and safe to re-run.

CREATE OR REPLACE FUNCTION public.emit_inventory_low()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
AS $fn$
DECLARE
  v_business_id UUID;
  v_id UUID;
  v_stock NUMERIC;
  v_reorder NUMERIC;
  v_old_stock NUMERIC;
  v_name TEXT;
BEGIN
  v_business_id := (NEW).business_id;
  v_id := (NEW).id;

  -- Only the taken branch is evaluated, so each model may name its own columns.
  -- A CASE expression would NOT work here: its result branches are compiled
  -- together, so naming a column absent from the record raises regardless of
  -- which branch is selected. IF/ELSIF keeps each reference in its own statement.
  IF TG_TABLE_NAME = 'inventory' THEN
    -- inventory has quantity + reorder_level. It has NO reorder_point column, so
    -- the original chain's reorder_point fallback is dropped rather than carried
    -- across: leaving it would reintroduce this exact defect the moment the
    -- trigger is attached to inventory.
    v_stock   := COALESCE((NEW).quantity, 0);
    v_reorder := COALESCE((NEW).reorder_level, 0);
    v_name    := (NEW).name;
    IF TG_OP <> 'INSERT' THEN
      v_old_stock := COALESCE((OLD).quantity, 0);
    END IF;
  ELSE
    -- products is the canonical model: stock + low_stock_threshold (001).
    v_stock   := COALESCE((NEW).stock, 0);
    v_reorder := COALESCE((NEW).low_stock_threshold, 0);
    v_name    := (NEW).name;
    IF TG_OP <> 'INSERT' THEN
      v_old_stock := COALESCE((OLD).stock, 0);
    END IF;
  END IF;

  IF v_reorder > 0 AND v_stock <= v_reorder THEN
    -- Emit only on a threshold crossing, not on every stock-touching write.
    IF TG_OP = 'INSERT' OR COALESCE(v_old_stock, 0) > v_reorder THEN
      PERFORM public.emit_business_event(
        p_business_id := v_business_id,
        p_event_type  := 'InventoryLow',
        p_entity_type := 'product',
        p_entity_id   := v_id,
        p_payload     := jsonb_build_object(
          'stock', v_stock,
          'reorder_level', v_reorder,
          'name', v_name
        ),
        p_source := 'system'
      );
    END IF;
  END IF;

  RETURN NEW;
END;
$fn$;

COMMENT ON FUNCTION public.emit_inventory_low() IS
  'InventoryLow emitter. Branches on TG_TABLE_NAME so products and inventory each read only their own columns; the previous single COALESCE named columns absent from products and aborted every product write.';
