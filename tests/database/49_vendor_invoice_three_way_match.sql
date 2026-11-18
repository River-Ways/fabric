-- Vendor invoice three-way matching: compare invoice value with received PO value,
-- prevent duplicate supplier references, and enforce active tenant membership.

BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('e4900000-0000-0000-0000-000000000001', 'invoice-owner@integrity.test'),
  ('e4900000-0000-0000-0000-000000000002', 'invoice-foreign@integrity.test'),
  ('e4900000-0000-0000-0000-000000000003', 'invoice-staff@integrity.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('e4901000-0000-0000-0000-000000000001', 'Invoice Org A'),
  ('e4901000-0000-0000-0000-000000000002', 'Invoice Org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('e4902000-0000-0000-0000-000000000001', 'Invoice Business A', 'e4901000-0000-0000-0000-000000000001'),
  ('e4902000-0000-0000-0000-000000000002', 'Invoice Business B', 'e4901000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
VALUES
  ('e4900000-0000-0000-0000-000000000001', 'e4902000-0000-0000-0000-000000000001', 'e4900000-0000-0000-0000-000000000001', 'Invoice Owner A', 'Invoice Owner A', 'invoice-owner@integrity.test', 'owner', 'owner', TRUE, TRUE),
  ('e4900000-0000-0000-0000-000000000002', 'e4902000-0000-0000-0000-000000000002', 'e4900000-0000-0000-0000-000000000002', 'Invoice Owner B', 'Invoice Owner B', 'invoice-foreign@integrity.test', 'owner', 'owner', TRUE, TRUE),
  ('e4900000-0000-0000-0000-000000000003', 'e4902000-0000-0000-0000-000000000001', 'e4900000-0000-0000-0000-000000000003', 'Invoice Staff A', 'Invoice Staff A', 'invoice-staff@integrity.test', 'staff', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.vendors (id, business_id, name, is_active)
VALUES
  ('e4903000-0000-0000-0000-000000000001', 'e4902000-0000-0000-0000-000000000001', 'Invoice Vendor A', TRUE),
  ('e4903000-0000-0000-0000-000000000002', 'e4902000-0000-0000-0000-000000000002', 'Invoice Vendor B', TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.purchase_orders (
  id, business_id, vendor_id, po_number, status, total_amount, currency, created_by
) VALUES
  ('e4904000-0000-0000-0000-000000000001', 'e4902000-0000-0000-0000-000000000001', 'e4903000-0000-0000-0000-000000000001', 'PO-INV-TEST-A', 'received', 300, 'NGN', 'e4900000-0000-0000-0000-000000000001'),
  ('e4904000-0000-0000-0000-000000000002', 'e4902000-0000-0000-0000-000000000002', 'e4903000-0000-0000-0000-000000000002', 'PO-INV-TEST-B', 'received', 100, 'NGN', 'e4900000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.purchase_order_items (id, po_id, product_id, description, quantity, unit_price, received_quantity)
VALUES
  ('e4905000-0000-0000-0000-000000000001', 'e4904000-0000-0000-0000-000000000001', NULL, 'Received item', 3, 100, 0),
  ('e4905000-0000-0000-0000-000000000002', 'e4904000-0000-0000-0000-000000000002', NULL, 'Foreign item', 1, 100, 1)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.goods_receipts (id, po_id, business_id, received_by, notes)
VALUES (
  'e4906000-0000-0000-0000-000000000001',
  'e4904000-0000-0000-0000-000000000001',
  'e4902000-0000-0000-0000-000000000001',
  'e4900000-0000-0000-0000-000000000001',
  'Test receipt evidence'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.goods_receipt_lines (id, goods_receipt_id, po_item_id, quantity_received)
VALUES (
  'e4907000-0000-0000-0000-000000000001',
  'e4906000-0000-0000-0000-000000000001',
  'e4905000-0000-0000-0000-000000000001',
  2
)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4900000-0000-0000-0000-000000000001', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $input_validation$
BEGIN
  BEGIN
    PERFORM public.record_vendor_invoice('e4904000-0000-0000-0000-000000000001','AB',200,'NGN',NULL,NULL,NULL);
    RAISE EXCEPTION 'TEST FAIL: short invoice number was accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%3 to 120 characters%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.record_vendor_invoice('e4904000-0000-0000-0000-000000000001','SUP-INV-BAD-CURRENCY',200,'USDX',NULL,NULL,NULL);
    RAISE EXCEPTION 'TEST FAIL: invalid currency code was accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%three-letter ISO currency code%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.record_vendor_invoice('e4904000-0000-0000-0000-000000000001','SUP-INV-ROUNDING',0.001,'NGN',NULL,NULL,NULL);
    RAISE EXCEPTION 'TEST FAIL: amount rounded to zero was accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%after currency rounding%' THEN RAISE; END IF;
  END;
  BEGIN
    PERFORM public.record_vendor_invoice('e4904000-0000-0000-0000-000000000001','SUP-INV-DATES',200,'NGN',CURRENT_DATE,CURRENT_DATE - 1,NULL);
    RAISE EXCEPTION 'TEST FAIL: due date before invoice date was accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%earlier than its invoice date%' THEN RAISE; END IF;
  END;
  RAISE NOTICE 'PASS: vendor invoice reference, currency, rounded amount and date validations';
END
$input_validation$;

SELECT public.record_vendor_invoice(
  'e4904000-0000-0000-0000-000000000001',
  'SUP-INV-001', 200, 'NGN', CURRENT_DATE, CURRENT_DATE + 30, 'Two units received'
);

DO $duplicate$
BEGIN
  PERFORM public.record_vendor_invoice(
    'e4904000-0000-0000-0000-000000000001',
    'sup-inv-001', 200, 'NGN', NULL, NULL, NULL
  );
  RAISE EXCEPTION 'TEST FAIL: duplicate vendor invoice reference was accepted';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%already been recorded%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: duplicate vendor invoice reference rejected';
END
$duplicate$;

SELECT public.record_vendor_invoice(
  'e4904000-0000-0000-0000-000000000001',
  'SUP-INV-002', 225, 'NGN', CURRENT_DATE, NULL, NULL
);
SELECT public.record_vendor_invoice(
  'e4904000-0000-0000-0000-000000000001',
  'SUP-INV-003', 200, 'NGN', CURRENT_DATE, NULL, NULL
);

DO $mismatch$
DECLARE v_id UUID;
BEGIN
  SELECT id INTO v_id FROM public.vendor_invoices WHERE invoice_number = 'SUP-INV-002';
  PERFORM public.match_vendor_invoice(v_id);
  RAISE EXCEPTION 'TEST FAIL: invoice with 25 NGN variance was matched';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%Three-way match failed%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: invoice amount variance rejected';
END
$mismatch$;

DO $tenant$
BEGIN
  PERFORM public.record_vendor_invoice(
    'e4904000-0000-0000-0000-000000000002',
    'FOREIGN-INV-001', 100, 'NGN', NULL, NULL, NULL
  );
  RAISE EXCEPTION 'TEST FAIL: foreign-business invoice was recorded';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%not found%' AND SQLERRM NOT LIKE '%not an active member%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: cross-business invoice recording rejected';
END
$tenant$;

-- Keep the invoice identifier outside the RLS-protected table so the
-- ordinary-staff test can exercise the RPC without granting invoice reads.
CREATE TEMP TABLE vendor_invoice_test_ids (id UUID PRIMARY KEY);
INSERT INTO vendor_invoice_test_ids
SELECT id FROM public.vendor_invoices WHERE invoice_number = 'SUP-INV-003';

-- Vendor invoices are finance-controlled: ordinary staff cannot read,
-- record, match or dispute supplier invoices.
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4900000-0000-0000-0000-000000000003', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $role_guard$
DECLARE v_id UUID; v_visible INTEGER;
BEGIN
  SELECT count(*) INTO v_visible FROM public.vendor_invoices;
  IF v_visible <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff can read vendor invoices';
  END IF;

  BEGIN
    PERFORM public.record_vendor_invoice(
      'e4904000-0000-0000-0000-000000000001',
      'STAFF-UNAUTHORIZED-INV', 200, 'NGN', CURRENT_DATE, NULL, NULL
    );
    RAISE EXCEPTION 'TEST FAIL: ordinary staff recorded a vendor invoice';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%Only an owner, admin, or manager can record vendor invoices%' THEN RAISE; END IF;
  END;

  SELECT id INTO v_id FROM vendor_invoice_test_ids LIMIT 1;
  BEGIN
    PERFORM public.match_vendor_invoice(v_id);
    RAISE EXCEPTION 'TEST FAIL: staff role matched a vendor invoice';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%Only an owner, admin, or manager%' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.dispute_vendor_invoice(v_id, 'Unauthorized dispute');
    RAISE EXCEPTION 'TEST FAIL: staff role disputed a vendor invoice';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%Only an owner, admin, or manager%' THEN RAISE; END IF;
  END;

  RAISE NOTICE 'PASS: vendor invoice access and actions require finance authority';
END
$role_guard$;
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4900000-0000-0000-0000-000000000003', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $role_guard$
DECLARE v_id UUID; v_visible INTEGER;
BEGIN
  SELECT count(*) INTO v_visible FROM public.vendor_invoices;
  IF v_visible <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: ordinary staff can read vendor invoices';
  END IF;
  SELECT id INTO v_id FROM vendor_invoice_test_ids LIMIT 1;
  PERFORM public.match_vendor_invoice(v_id);
  RAISE EXCEPTION 'TEST FAIL: staff role matched a vendor invoice';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%Only an owner, admin, or manager%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: invoice match requires owner/admin/manager authority';
END
$role_guard$;

SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e4900000-0000-0000-0000-000000000001', 'role', 'authenticated')::TEXT,
  FALSE
);

DO $dispute_reason_validation$
DECLARE v_id UUID;
BEGIN
  SELECT id INTO v_id FROM public.vendor_invoices WHERE invoice_number = 'SUP-INV-003';
  BEGIN
    PERFORM public.dispute_vendor_invoice(v_id, 'short');
    RAISE EXCEPTION 'TEST FAIL: short vendor invoice dispute reason was accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM NOT LIKE '%8 to 1000 characters%' THEN RAISE; END IF;
  END;
  RAISE NOTICE 'PASS: vendor invoice dispute reason has bounded length';
END
$dispute_reason_validation$;

DO $dispute$
DECLARE v_id UUID;
BEGIN
  SELECT id INTO v_id FROM public.vendor_invoices WHERE invoice_number = 'SUP-INV-003';
  PERFORM public.dispute_vendor_invoice(v_id, 'Supplier quantity differs from receiving record');
  IF (SELECT status FROM public.vendor_invoices WHERE id = v_id) <> 'disputed' THEN
    RAISE EXCEPTION 'TEST FAIL: dispute status not persisted';
  END IF;
  IF (SELECT dispute_reason FROM public.vendor_invoices WHERE id = v_id)
    <> 'Supplier quantity differs from receiving record' THEN
    RAISE EXCEPTION 'TEST FAIL: dispute reason not persisted';
  END IF;
  RAISE NOTICE 'PASS: dispute reason and state are persisted';
END
$dispute$;

DO $match$
DECLARE
  v_id UUID;
  v_result RECORD;
BEGIN
  SELECT id INTO v_id FROM public.vendor_invoices WHERE invoice_number = 'SUP-INV-001';
  SELECT * INTO v_result FROM public.match_vendor_invoice(v_id);
  IF v_result.status <> 'matched' OR v_result.received_value <> 200
     OR v_result.invoice_amount <> 200 OR v_result.variance <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: exact three-way match returned unexpected values';
  END IF;
  RAISE NOTICE 'PASS: exact received-value/invoice match approved';
END
$match$;

DO $assert$
BEGIN
  IF (SELECT status FROM public.vendor_invoices WHERE invoice_number = 'SUP-INV-001') <> 'matched' THEN
    RAISE EXCEPTION 'TEST FAIL: matched invoice status not persisted';
  END IF;
  IF (SELECT status FROM public.vendor_invoices WHERE invoice_number = 'SUP-INV-002') <> 'pending_match' THEN
    RAISE EXCEPTION 'TEST FAIL: failed match changed invoice status';
  END IF;
  RAISE NOTICE 'PASS: match failure leaves invoice pending and match success is recorded';
END
$assert$;

RESET ROLE;
ROLLBACK;
