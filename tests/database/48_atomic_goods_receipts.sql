-- Goods-receipt regression: atomic persistence, quantity limits, tenant scope,
-- and whole-unit constraints for integer stock tracking.

BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('e4800000-0000-0000-0000-000000000001', 'receipt-owner@integrity.test'),
  ('e4800000-0000-0000-0000-000000000002', 'receipt-foreign@integrity.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('e4801000-0000-0000-0000-000000000001', 'Receipt Org A'),
  ('e4801000-0000-0000-0000-000000000002', 'Receipt Org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('e4802000-0000-0000-0000-000000000001', 'Receipt Business A', 'e4801000-0000-0000-0000-000000000001'),
  ('e4802000-0000-0000-0000-000000000002', 'Receipt Business B', 'e4801000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
VALUES
  ('e4800000-0000-0000-0000-000000000001', 'e4802000-0000-0000-0000-000000000001', 'e4800000-0000-0000-0000-000000000001', 'Receipt Owner A', 'Receipt Owner A', 'receipt-owner@integrity.test', 'owner', 'owner', TRUE, TRUE),
  ('e4800000-0000-0000-0000-000000000002', 'e4802000-0000-0000-0000-000000000002', 'e4800000-0000-0000-0000-000000000002', 'Receipt Owner B', 'Receipt Owner B', 'receipt-foreign@integrity.test', 'owner', 'owner', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.vendors (id, business_id, name, is_active)
VALUES
  ('e4803000-0000-0000-0000-000000000001', 'e4802000-0000-0000-0000-000000000001', 'Receipt Vendor A', TRUE),
  ('e4803000-0000-0000-0000-000000000002', 'e4802000-0000-0000-0000-000000000002', 'Receipt Vendor B', TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.products (id, business_id, name, sku, price, cost, stock, low_stock_threshold)
VALUES
  ('e4804000-0000-0000-0000-000000000001', 'e4802000-0000-0000-0000-000000000001', 'Receipt Product A', 'RCV-001', 10, 5, 10, 2),
  ('e4804000-0000-0000-0000-000000000002', 'e4802000-0000-0000-0000-000000000002', 'Receipt Product B', 'RCV-002', 10, 5, 10, 2)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.purchase_orders (
  id, business_id, vendor_id, po_number, status, total_amount, currency, created_by
) VALUES
  ('e4805000-0000-0000-0000-000000000001', 'e4802000-0000-0000-0000-000000000001', 'e4803000-0000-0000-0000-000000000001', 'PO-RCV-TEST-A', 'sent', 0, 'NGN', 'e4800000-0000-0000-0000-000000000001'),
  ('e4805000-0000-0000-0000-000000000002', 'e4802000-0000-0000-0000-000000000002', 'e4803000-0000-0000-0000-000000000002', 'PO-RCV-TEST-B', 'sent', 0, 'NGN', 'e4800000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.purchase_order_items (id, po_id, product_id, description, quantity, unit_price, received_quantity)
VALUES
  ('e4806000-0000-0000-0000-000000000001', 'e4805000-0000-0000-0000-000000000001', 'e4804000-0000-0000-0000-000000000001', 'Stocked item', 5, 5, 0),
  ('e4806000-0000-0000-0000-000000000002', 'e4805000-0000-0000-0000-000000000001', NULL, 'Custom service', 2, 10, 0)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4800000-0000-0000-0000-000000000001', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $product_scope$
BEGIN
  INSERT INTO public.purchase_order_items (
    id, po_id, product_id, description, quantity, unit_price
  ) VALUES (
    'e4806000-0000-0000-0000-000000000003',
    'e4805000-0000-0000-0000-000000000001',
    'e4804000-0000-0000-0000-000000000002',
    'Foreign tenant product', 1, 1
  );
  RAISE EXCEPTION 'TEST FAIL: cross-business product was attached to a PO';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%does not belong to the purchase-order business%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: cross-business product cannot be attached to a PO';
END
$product_scope$;

SELECT * FROM public.record_goods_receipt(
  'e4805000-0000-0000-0000-000000000001',
  '[{"po_item_id":"e4806000-0000-0000-0000-000000000001","quantity_received":2},{"po_item_id":"e4806000-0000-0000-0000-000000000002","quantity_received":1}]'::jsonb,
  'Initial receipt',
  'e4808000-0000-0000-0000-000000000001'
);

DO $receipt_idempotency$
DECLARE v_original UUID; v_replayed UUID; v_count INTEGER; v_stock INTEGER; v_received NUMERIC;
BEGIN
  SELECT id INTO v_original FROM public.goods_receipts
  WHERE business_id = 'e4802000-0000-0000-0000-000000000001'
    AND idempotency_key = 'e4808000-0000-0000-0000-000000000001';

  SELECT goods_receipt_id INTO v_replayed
  FROM public.record_goods_receipt(
    'e4805000-0000-0000-0000-000000000001',
    '[{"po_item_id":"e4806000-0000-0000-0000-000000000001","quantity_received":2},{"po_item_id":"e4806000-0000-0000-0000-000000000002","quantity_received":1}]'::jsonb,
    'Initial receipt',
    'e4808000-0000-0000-0000-000000000001'
  );

  SELECT count(*) INTO v_count FROM public.goods_receipts
  WHERE idempotency_key = 'e4808000-0000-0000-0000-000000000001';
  SELECT stock INTO v_stock FROM public.products WHERE id = 'e4804000-0000-0000-0000-000000000001';
  SELECT received_quantity INTO v_received FROM public.purchase_order_items WHERE id = 'e4806000-0000-0000-0000-000000000001';

  IF v_original IS NULL OR v_replayed <> v_original OR v_count <> 1 OR v_stock <> 12 OR v_received <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: retry duplicated receipt or inventory movement';
  END IF;

  BEGIN
    PERFORM public.record_goods_receipt(
      'e4805000-0000-0000-0000-000000000001',
      '[{"po_item_id":"e4806000-0000-0000-0000-000000000001","quantity_received":1}]'::jsonb,
      'Changed retry payload',
      'e4808000-0000-0000-0000-000000000001'
    );
    RAISE EXCEPTION 'TEST FAIL: idempotency key was reused with a different payload';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%already used with different details%' THEN RAISE; END IF;
  END;
  RAISE NOTICE 'PASS: goods receipt retries are idempotent and payload-bound';
END
$receipt_idempotency$;

DO $over$
BEGIN
  PERFORM public.record_goods_receipt(
    'e4805000-0000-0000-0000-000000000001',
    '[{"po_item_id":"e4806000-0000-0000-0000-000000000001","quantity_received":4}]'::jsonb,
    NULL,
    'e4808000-0000-0000-0000-000000000002'
  );
  RAISE EXCEPTION 'TEST FAIL: over-receipt was accepted';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%outstanding quantity%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: over-receipt rejected';
END
$over$;

DO $fraction$
BEGIN
  PERFORM public.record_goods_receipt(
    'e4805000-0000-0000-0000-000000000001',
    '[{"po_item_id":"e4806000-0000-0000-0000-000000000001","quantity_received":0.5}]'::jsonb,
    NULL,
    'e4808000-0000-0000-0000-000000000003'
  );
  RAISE EXCEPTION 'TEST FAIL: fractional stock receipt was accepted';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%whole units%' AND SQLERRM NOT LIKE '%outstanding quantity%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: fractional stock receipt rejected';
END
$fraction$;

DO $tenant$
BEGIN
  PERFORM public.record_goods_receipt(
    'e4805000-0000-0000-0000-000000000002',
    '[{"po_item_id":"e4806000-0000-0000-0000-000000000001","quantity_received":1}]'::jsonb,
    NULL,
    'e4808000-0000-0000-0000-000000000004'
  );
  RAISE EXCEPTION 'TEST FAIL: foreign-business receipt was accepted';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%not found%' AND SQLERRM NOT LIKE '%not an active member%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: receipt cannot be recorded against another business';
END
$tenant$;

RESET ROLE;

DO $assert$
DECLARE
  v_receipts INTEGER;
  v_stock INTEGER;
  v_received NUMERIC;
  v_status TEXT;
BEGIN
  SELECT count(*) INTO v_receipts FROM public.goods_receipts WHERE po_id = 'e4805000-0000-0000-0000-000000000001';
  SELECT stock INTO v_stock FROM public.products WHERE id = 'e4804000-0000-0000-0000-000000000001';
  SELECT received_quantity INTO v_received FROM public.purchase_order_items WHERE id = 'e4806000-0000-0000-0000-000000000001';
  SELECT status INTO v_status FROM public.purchase_orders WHERE id = 'e4805000-0000-0000-0000-000000000001';

  IF v_receipts <> 1 OR v_stock <> 12 OR v_received <> 2 OR v_status <> 'partially_received' THEN
    RAISE EXCEPTION 'TEST FAIL: receipt results inconsistent (receipts %, stock %, received %, status %)', v_receipts, v_stock, v_received, v_status;
  END IF;

  RAISE NOTICE 'PASS: receipt header, line quantity, PO state, and product stock committed together';
END
$assert$;

ROLLBACK;
