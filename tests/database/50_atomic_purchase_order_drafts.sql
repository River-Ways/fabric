-- Draft PO lifecycle: create/edit and status transitions are atomic and tenant-scoped.

BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('e5000000-0000-0000-0000-000000000001', 'po-owner@integrity.test'),
  ('e5000000-0000-0000-0000-000000000002', 'po-staff@integrity.test'),
  ('e5000000-0000-0000-0000-000000000003', 'po-foreign@integrity.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('e5001000-0000-0000-0000-000000000001', 'PO Org A'),
  ('e5001000-0000-0000-0000-000000000002', 'PO Org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('e5002000-0000-0000-0000-000000000001', 'PO Business A', 'e5001000-0000-0000-0000-000000000001'),
  ('e5002000-0000-0000-0000-000000000002', 'PO Business B', 'e5001000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
VALUES
  ('e5000000-0000-0000-0000-000000000001', 'e5002000-0000-0000-0000-000000000001', 'e5000000-0000-0000-0000-000000000001', 'PO Owner', 'PO Owner', 'po-owner@integrity.test', 'owner', 'owner', TRUE, TRUE),
  ('e5000000-0000-0000-0000-000000000002', 'e5002000-0000-0000-0000-000000000001', 'e5000000-0000-0000-0000-000000000002', 'PO Staff', 'PO Staff', 'po-staff@integrity.test', 'staff', 'staff', TRUE, TRUE),
  ('e5000000-0000-0000-0000-000000000003', 'e5002000-0000-0000-0000-000000000002', 'e5000000-0000-0000-0000-000000000003', 'PO Foreign', 'PO Foreign', 'po-foreign@integrity.test', 'owner', 'owner', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.vendors (id, business_id, name, is_active)
VALUES
  ('e5003000-0000-0000-0000-000000000001', 'e5002000-0000-0000-0000-000000000001', 'PO Vendor A', TRUE),
  ('e5003000-0000-0000-0000-000000000002', 'e5002000-0000-0000-0000-000000000002', 'PO Vendor B', TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.products (id, business_id, name, sku, price, cost, stock, low_stock_threshold)
VALUES
  ('e5004000-0000-0000-0000-000000000001', 'e5002000-0000-0000-0000-000000000001', 'PO Product A', 'PO-A', 20, 10, 5, 1),
  ('e5004000-0000-0000-0000-000000000002', 'e5002000-0000-0000-0000-000000000002', 'PO Product B', 'PO-B', 20, 10, 5, 1)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e5000000-0000-0000-0000-000000000001', 'role', 'authenticated')::TEXT,
  FALSE
);

SELECT * FROM public.save_purchase_order_draft(
  NULL,
  'e5002000-0000-0000-0000-000000000001',
  'e5003000-0000-0000-0000-000000000001',
  CURRENT_DATE + 7,
  'Atomic draft test',
  '[{"product_id":"e5004000-0000-0000-0000-000000000001","description":"PO Product A","quantity":2,"unit_price":10},{"product_id":null,"description":"Setup service","quantity":1,"unit_price":5}]'::jsonb
);

DO $create$
DECLARE v_po UUID; v_total NUMERIC; v_count INTEGER;
BEGIN
  SELECT id, total_amount INTO v_po, v_total
  FROM public.purchase_orders WHERE notes = 'Atomic draft test';
  SELECT count(*) INTO v_count FROM public.purchase_order_items WHERE po_id = v_po;
  IF v_po IS NULL OR v_total <> 25 OR v_count <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: draft PO should have two lines and total 25 (id %, total %, lines %)', v_po, v_total, v_count;
  END IF;
  RAISE NOTICE 'PASS: draft header, lines and total committed together';
END
$create$;

DO $invalid$
DECLARE v_po UUID; v_count INTEGER; v_total NUMERIC;
BEGIN
  SELECT id INTO v_po FROM public.purchase_orders WHERE notes = 'Atomic draft test';
  PERFORM public.save_purchase_order_draft(
    v_po,
    'e5002000-0000-0000-0000-000000000001',
    'e5003000-0000-0000-0000-000000000001',
    CURRENT_DATE + 9,
    'Should not persist',
    '[{"product_id":"e5004000-0000-0000-0000-000000000001","description":"Bad line","quantity":-1,"unit_price":10}]'::jsonb
  );
  RAISE EXCEPTION 'TEST FAIL: invalid PO edit was accepted';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%positive quantity%' THEN RAISE; END IF;
  SELECT count(*), max(total_amount) INTO v_count, v_total
  FROM public.purchase_orders WHERE notes = 'Atomic draft test';
  IF v_count <> 1 OR v_total <> 25 THEN
    RAISE EXCEPTION 'TEST FAIL: invalid edit changed existing draft';
  END IF;
  RAISE NOTICE 'PASS: invalid edit rolled back without damaging existing draft';
END
$invalid$;

DO $tenant$
DECLARE v_foreign UUID;
BEGIN
  PERFORM public.save_purchase_order_draft(
    NULL,
    'e5002000-0000-0000-0000-000000000001',
    'e5003000-0000-0000-0000-000000000002',
    NULL, NULL,
    '[{"product_id":null,"description":"Foreign vendor","quantity":1,"unit_price":1}]'::jsonb
  );
  RAISE EXCEPTION 'TEST FAIL: foreign-business vendor was accepted';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%active vendor from the current business%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: cross-business vendor rejected';
END
$tenant$;

DO $product$
BEGIN
  PERFORM public.save_purchase_order_draft(
    NULL,
    'e5002000-0000-0000-0000-000000000001',
    'e5003000-0000-0000-0000-000000000001',
    NULL, NULL,
    '[{"product_id":"e5004000-0000-0000-0000-000000000002","description":"Foreign product","quantity":1,"unit_price":1}]'::jsonb
  );
  RAISE EXCEPTION 'TEST FAIL: foreign-business product was accepted';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%unavailable in the current business%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: cross-business product rejected';
END
$product$;

DO $write_guard$
DECLARE v_po UUID;
BEGIN
  SELECT id INTO v_po FROM public.purchase_orders WHERE notes = 'Atomic draft test';
  BEGIN
    INSERT INTO public.purchase_order_items (po_id, description, quantity, unit_price)
    VALUES (v_po, 'Direct write attempt', 1, 1);
    RAISE EXCEPTION 'TEST FAIL: authenticated user inserted a PO line outside the RPC';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: PO line writes are RPC-only';
  END;

  BEGIN
    UPDATE public.purchase_orders SET status = 'cancelled' WHERE id = v_po;
    RAISE EXCEPTION 'TEST FAIL: authenticated user changed PO status outside the RPC';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: PO header/status writes are RPC-only';
  END;
END
$write_guard$;

DO $status$
DECLARE v_po UUID; v_status TEXT;
BEGIN
  SELECT id INTO v_po FROM public.purchase_orders WHERE notes = 'Atomic draft test';
  PERFORM public.transition_purchase_order(v_po, 'sent');
  SELECT status INTO v_status FROM public.purchase_orders WHERE id = v_po;
  IF v_status <> 'sent' THEN RAISE EXCEPTION 'TEST FAIL: PO was not marked sent'; END IF;
  RAISE NOTICE 'PASS: owner can record sent state after valid draft';
END
$status$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e5000000-0000-0000-0000-000000000002', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $role$
DECLARE v_po UUID; v_vendor_count INTEGER;
BEGIN
  SELECT id INTO v_po FROM public.purchase_orders WHERE notes = 'Atomic draft test';
  PERFORM public.transition_purchase_order(v_po, 'closed');
  RAISE EXCEPTION 'TEST FAIL: staff closed a purchase order';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%Only an owner, admin, or manager%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: staff cannot close purchase orders';
END
$role$;

DO $vendor_write_guard$
DECLARE v_affected INTEGER;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.vendors WHERE id = 'e5003000-0000-0000-0000-000000000001') THEN
    RAISE EXCEPTION 'TEST FAIL: active staff cannot read vendor directory';
  END IF;

  UPDATE public.vendors SET name = 'Tampered by staff'
  WHERE id = 'e5003000-0000-0000-0000-000000000001';
  GET DIAGNOSTICS v_affected = ROW_COUNT;
  IF v_affected <> 0 OR (SELECT name FROM public.vendors WHERE id = 'e5003000-0000-0000-0000-000000000001') = 'Tampered by staff' THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff edited vendor records';
  END IF;
  RAISE NOTICE 'PASS: ordinary staff cannot edit vendor records';

  BEGIN
    INSERT INTO public.vendors (business_id, name, is_active)
    VALUES ('e5002000-0000-0000-0000-000000000001', 'Unauthorized vendor', TRUE);
    RAISE EXCEPTION 'TEST FAIL: ordinary staff created vendor records';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: ordinary staff cannot create vendor records';
  END;

  DELETE FROM public.vendors WHERE id = 'e5003000-0000-0000-0000-000000000001';
  GET DIAGNOSTICS v_affected = ROW_COUNT;
  IF v_affected <> 0 OR NOT EXISTS (SELECT 1 FROM public.vendors WHERE id = 'e5003000-0000-0000-0000-000000000001') THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff deleted vendor records';
  END IF;
  RAISE NOTICE 'PASS: ordinary staff cannot delete vendor records';
END
$vendor_write_guard$;

RESET ROLE;
ROLLBACK;
