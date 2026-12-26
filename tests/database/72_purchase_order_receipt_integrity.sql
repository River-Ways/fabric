-- Purchase order roles and goods-receipt relationship integrity.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('af100000-0000-0000-0000-000000000001', 'po-owner@example.test'),
  ('af100000-0000-0000-0000-000000000002', 'po-manager@example.test'),
  ('af100000-0000-0000-0000-000000000003', 'po-staff@example.test'),
  ('af100000-0000-0000-0000-000000000004', 'po-owner-b@example.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('af200000-0000-0000-0000-000000000001', 'PO org A'),
  ('af200000-0000-0000-0000-000000000002', 'PO org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('af300000-0000-0000-0000-000000000001', 'PO business A', 'af200000-0000-0000-0000-000000000001'),
  ('af300000-0000-0000-0000-000000000002', 'PO business B', 'af200000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, email, name, full_name, role, member_kind, is_active, active)
VALUES
  ('af400000-0000-0000-0000-000000000001', 'af300000-0000-0000-0000-000000000001', 'af100000-0000-0000-0000-000000000001', 'po-owner@example.test', 'PO Owner', 'PO Owner', 'owner', 'owner', true, true),
  ('af400000-0000-0000-0000-000000000002', 'af300000-0000-0000-0000-000000000001', 'af100000-0000-0000-0000-000000000002', 'po-manager@example.test', 'PO Manager', 'PO Manager', 'manager', 'staff', true, true),
  ('af400000-0000-0000-0000-000000000003', 'af300000-0000-0000-0000-000000000001', 'af100000-0000-0000-0000-000000000003', 'po-staff@example.test', 'PO Staff', 'PO Staff', 'staff', 'staff', true, true),
  ('af400000-0000-0000-0000-000000000004', 'af300000-0000-0000-0000-000000000002', 'af100000-0000-0000-0000-000000000004', 'po-owner-b@example.test', 'PO Owner B', 'PO Owner B', 'owner', 'owner', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.vendors (id, business_id, name) VALUES
  ('af500000-0000-0000-0000-000000000001', 'af300000-0000-0000-0000-000000000001', 'Vendor A'),
  ('af500000-0000-0000-0000-000000000002', 'af300000-0000-0000-0000-000000000002', 'Vendor B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.purchase_orders (id, business_id, vendor_id, po_number, status, created_by)
VALUES
  ('af600000-0000-0000-0000-000000000001', 'af300000-0000-0000-0000-000000000001', 'af500000-0000-0000-0000-000000000001', 'PO-TEST-A-001', 'draft', 'af400000-0000-0000-0000-000000000001'),
  ('af600000-0000-0000-0000-000000000002', 'af300000-0000-0000-0000-000000000002', 'af500000-0000-0000-0000-000000000002', 'PO-TEST-B-001', 'draft', 'af400000-0000-0000-0000-000000000004')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.purchase_order_items (id, po_id, description, quantity, unit_price, received_quantity)
VALUES
  ('af700000-0000-0000-0000-000000000001', 'af600000-0000-0000-0000-000000000001', 'Business A item', 2, 10, 0),
  ('af700000-0000-0000-0000-000000000002', 'af600000-0000-0000-0000-000000000002', 'Business B item', 2, 10, 0)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.goods_receipts (id, po_id, business_id, received_by)
VALUES ('af800000-0000-0000-0000-000000000001', 'af600000-0000-0000-0000-000000000001', 'af300000-0000-0000-0000-000000000001', 'af400000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

-- Manager can create a PO and its lines, but cannot update/delete existing POs.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  '{"sub":"af100000-0000-0000-0000-000000000002","role":"authenticated"}', false);

INSERT INTO public.purchase_orders (id, business_id, vendor_id, po_number, status, created_by)
VALUES ('af600000-0000-0000-0000-000000000003', 'af300000-0000-0000-0000-000000000001', 'af500000-0000-0000-0000-000000000001', 'PO-TEST-A-MGR', 'draft', 'af400000-0000-0000-0000-000000000002');

INSERT INTO public.purchase_order_items (po_id, description, quantity, unit_price)
VALUES ('af600000-0000-0000-0000-000000000003', 'Manager line', 1, 5);

DO $manager_line_scope$
BEGIN
  BEGIN
    INSERT INTO public.purchase_order_items (po_id, description, quantity, unit_price)
    VALUES ('af600000-0000-0000-0000-000000000001', 'Unauthorized line', 1, 5);
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: manager cannot edit a PO owned by another user';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: manager inserted a line into a PO owned by another user';
END
$manager_line_scope$;

DO $manager_denial$
DECLARE affected integer;
BEGIN
  UPDATE public.purchase_orders SET status='sent'
  WHERE id='af600000-0000-0000-0000-000000000001';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN RAISE EXCEPTION 'FAIL: manager updated an existing PO'; END IF;

  DELETE FROM public.purchase_orders WHERE id='af600000-0000-0000-0000-000000000001';
  GET DIAGNOSTICS affected = ROW_COUNT;
  IF affected <> 0 THEN RAISE EXCEPTION 'FAIL: manager deleted an existing PO'; END IF;
END
$manager_denial$;

-- The manager may receive goods only against an item belonging to the
-- receipt's own PO. The trigger rejects a cross-business item ID.
DO $cross_po_item$
BEGIN
  BEGIN
    INSERT INTO public.goods_receipt_lines (goods_receipt_id, po_item_id, quantity_received)
    VALUES ('af800000-0000-0000-0000-000000000001', 'af700000-0000-0000-0000-000000000002', 1);
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: foreign purchase-order item rejected by receipt trigger';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: goods receipt accepted item from another business PO';
END
$cross_po_item$;

-- Correct receipt line succeeds and advances only the matching PO.
INSERT INTO public.goods_receipt_lines (goods_receipt_id, po_item_id, quantity_received)
VALUES ('af800000-0000-0000-0000-000000000001', 'af700000-0000-0000-0000-000000000001', 2);

DO $over_receipt$
BEGIN
  BEGIN
    INSERT INTO public.goods_receipt_lines (goods_receipt_id, po_item_id, quantity_received)
    VALUES ('af800000-0000-0000-0000-000000000001', 'af700000-0000-0000-0000-000000000001', 1);
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: over-receipt rejected';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: over-receipt accepted';
END
$over_receipt$;

-- Ordinary staff cannot create purchase orders.
SELECT set_config('request.jwt.claims',
  '{"sub":"af100000-0000-0000-0000-000000000003","role":"authenticated"}', false);

DO $staff_denial$
BEGIN
  BEGIN
    INSERT INTO public.purchase_orders (business_id, vendor_id, po_number, status, created_by)
    VALUES ('af300000-0000-0000-0000-000000000001', 'af500000-0000-0000-0000-000000000001', 'PO-TEST-A-STAFF', 'draft', 'af400000-0000-0000-0000-000000000003');
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: ordinary staff PO creation denied';
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL: ordinary staff created purchase order';
END
$staff_denial$;

RESET ROLE;

DO $persisted$
BEGIN
  IF (SELECT received_quantity FROM public.purchase_order_items WHERE id='af700000-0000-0000-0000-000000000001') <> 2 THEN
    RAISE EXCEPTION 'FAIL: valid receipt did not update own PO item';
  END IF;
  IF (SELECT received_quantity FROM public.purchase_order_items WHERE id='af700000-0000-0000-0000-000000000002') <> 0 THEN
    RAISE EXCEPTION 'FAIL: cross-business PO item was modified';
  END IF;
  IF (SELECT status FROM public.purchase_orders WHERE id='af600000-0000-0000-0000-000000000001') <> 'received' THEN
    RAISE EXCEPTION 'FAIL: valid receipt did not advance own PO';
  END IF;
  IF (SELECT status FROM public.purchase_orders WHERE id='af600000-0000-0000-0000-000000000002') <> 'draft' THEN
    RAISE EXCEPTION 'FAIL: cross-business PO status changed';
  END IF;
  IF (SELECT total_amount FROM public.purchase_orders WHERE id='af600000-0000-0000-0000-000000000003') <> 5 THEN
    RAISE EXCEPTION 'FAIL: manager-created PO total was not recomputed';
  END IF;
  RAISE NOTICE 'PASS: purchase order role, receipt integrity and total recomputation boundaries';
END
$persisted$;

ROLLBACK;
