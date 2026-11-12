-- RFQ award must atomically create a reviewable draft purchase order.
-- Run after the complete migration chain in the disposable verification DB.

BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('e4700000-0000-0000-0000-000000000001', 'rfq-owner@integrity.test'),
  ('e4700000-0000-0000-0000-000000000002', 'rfq-foreign-owner@integrity.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('e4701000-0000-0000-0000-000000000001', 'RFQ Integrity Org A'),
  ('e4701000-0000-0000-0000-000000000002', 'RFQ Integrity Org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('e4702000-0000-0000-0000-000000000001', 'RFQ Integrity Business A', 'e4701000-0000-0000-0000-000000000001'),
  ('e4702000-0000-0000-0000-000000000002', 'RFQ Integrity Business B', 'e4701000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
VALUES
  ('e4700000-0000-0000-0000-000000000001', 'e4702000-0000-0000-0000-000000000001', 'e4700000-0000-0000-0000-000000000001', 'RFQ Owner A', 'RFQ Owner A', 'rfq-owner@integrity.test', 'owner', 'owner', TRUE, TRUE),
  ('e4700000-0000-0000-0000-000000000002', 'e4702000-0000-0000-0000-000000000002', 'e4700000-0000-0000-0000-000000000002', 'RFQ Owner B', 'RFQ Owner B', 'rfq-foreign-owner@integrity.test', 'owner', 'owner', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.vendors (id, business_id, name, is_active)
VALUES
  ('e4703000-0000-0000-0000-000000000001', 'e4702000-0000-0000-0000-000000000001', 'RFQ Vendor A', TRUE),
  ('e4703000-0000-0000-0000-000000000002', 'e4702000-0000-0000-0000-000000000002', 'RFQ Vendor B', TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.rfqs (id, business_id, vendor_id, vendor_name, status, currency, total_quoted)
VALUES
  ('e4704000-0000-0000-0000-000000000001', 'e4702000-0000-0000-0000-000000000001', 'e4703000-0000-0000-0000-000000000001', 'RFQ Vendor A', 'responded', 'NGN', 350),
  ('e4704000-0000-0000-0000-000000000002', 'e4702000-0000-0000-0000-000000000001', 'e4703000-0000-0000-0000-000000000001', 'RFQ Vendor A', 'responded', 'NGN', 0),
  ('e4704000-0000-0000-0000-000000000003', 'e4702000-0000-0000-0000-000000000002', 'e4703000-0000-0000-0000-000000000002', 'RFQ Vendor B', 'responded', 'NGN', 100)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.rfq_line_items (id, rfq_id, description, quantity, unit_price, total)
VALUES
  ('e4705000-0000-0000-0000-000000000001', 'e4704000-0000-0000-0000-000000000001', 'Material A', 2, 100, 200),
  ('e4705000-0000-0000-0000-000000000002', 'e4704000-0000-0000-0000-000000000001', 'Material B', 1, 150, 150)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4700000-0000-0000-0000-000000000001', 'role', 'authenticated')::TEXT,
  FALSE
);

SELECT * FROM public.award_rfq_create_purchase_order('e4704000-0000-0000-0000-000000000001');

DO $negative$
BEGIN
  PERFORM public.award_rfq_create_purchase_order('e4704000-0000-0000-0000-000000000002');
  RAISE EXCEPTION 'TEST FAIL: RFQ without quote lines was awarded';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%no quoted line items%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: empty RFQ cannot be awarded';
END
$negative$;

DO $tenant$
BEGIN
  PERFORM public.award_rfq_create_purchase_order('e4704000-0000-0000-0000-000000000003');
  RAISE EXCEPTION 'TEST FAIL: cross-business RFQ was awarded';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%not a member of this RFQ business%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: cross-business RFQ award rejected';
END
$tenant$;

RESET ROLE;

DO $assert$
DECLARE
  v_po_id UUID;
  v_po_status TEXT;
  v_po_total NUMERIC;
  v_line_count INTEGER;
BEGIN
  SELECT id, status, total_amount INTO v_po_id, v_po_status, v_po_total
  FROM public.purchase_orders
  WHERE business_id = 'e4702000-0000-0000-0000-000000000001'
    AND created_by = 'e4700000-0000-0000-0000-000000000001'
    AND notes LIKE '%e4704000-0000-0000-0000-000000000001%'
  ORDER BY created_at DESC
  LIMIT 1;

  SELECT count(*) INTO v_line_count
  FROM public.purchase_order_items
  WHERE po_id = v_po_id;

  IF v_po_id IS NULL OR v_po_status <> 'draft' OR v_po_total <> 350 OR v_line_count <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: expected draft PO with 2 lines and total 350; got id %, status %, total %, lines %', v_po_id, v_po_status, v_po_total, v_line_count;
  END IF;

  IF (SELECT status FROM public.rfqs WHERE id = 'e4704000-0000-0000-0000-000000000001') <> 'awarded' THEN
    RAISE EXCEPTION 'TEST FAIL: successful RFQ was not marked awarded';
  END IF;
  IF (SELECT status FROM public.rfqs WHERE id = 'e4704000-0000-0000-0000-000000000002') <> 'responded' THEN
    RAISE EXCEPTION 'TEST FAIL: failed RFQ award changed its status';
  END IF;

  RAISE NOTICE 'PASS: RFQ award, draft PO, line items, and recalculated total are consistent';
END
$assert$;

ROLLBACK;
