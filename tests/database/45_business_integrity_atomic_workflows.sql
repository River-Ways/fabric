-- AVX-001/002/027/028: critical business status transitions.
-- Proves leave decisions target the requester and commit with balance/history,
-- and quote conversion creates header + lines + status in one transaction.
-- Run after the complete migration chain:
--   psql -v ON_ERROR_STOP=1 -f tests/database/45_business_integrity_atomic_workflows.sql

BEGIN;
CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.business_integrity_set_user(p_user UUID)
RETURNS VOID LANGUAGE SQL AS $$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user::TEXT, 'role', 'authenticated')::TEXT,
    FALSE
  );
$$;

CREATE OR REPLACE FUNCTION tests.business_integrity_assert(p_condition BOOLEAN, p_message TEXT)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
  IF p_condition IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: % -- got %', p_message, p_condition;
  END IF;
  RAISE NOTICE 'ok: %', p_message;
END;
$$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- Stable isolated fixtures; all writes roll back at the end of this test.
INSERT INTO auth.users (id, email) VALUES
  ('e4500000-0000-0000-0000-000000000001', 'owner@integrity.test'),
  ('e4500000-0000-0000-0000-000000000002', 'employee@integrity.test'),
  ('e4500000-0000-0000-0000-000000000003', 'foreign-owner@integrity.test'),
  ('e4500000-0000-0000-0000-000000000004', 'foreign-employee@integrity.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('e4501000-0000-0000-0000-000000000001', 'Integrity Org A'),
  ('e4501000-0000-0000-0000-000000000002', 'Integrity Org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('e4502000-0000-0000-0000-000000000001', 'Integrity Business A', 'e4501000-0000-0000-0000-000000000001'),
  ('e4502000-0000-0000-0000-000000000002', 'Integrity Business B', 'e4501000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
  ('e4500000-0000-0000-0000-000000000001', 'e4502000-0000-0000-0000-000000000001', 'e4500000-0000-0000-0000-000000000001', 'Integrity Owner', 'owner@integrity.test', 'owner', 'owner', TRUE, TRUE),
  ('e4500000-0000-0000-0000-000000000002', 'e4502000-0000-0000-0000-000000000001', 'e4500000-0000-0000-0000-000000000002', 'Integrity Employee', 'employee@integrity.test', 'staff', 'staff', TRUE, TRUE),
  ('e4500000-0000-0000-0000-000000000003', 'e4502000-0000-0000-0000-000000000002', 'e4500000-0000-0000-0000-000000000003', 'Foreign Owner', 'foreign-owner@integrity.test', 'owner', 'owner', TRUE, TRUE),
  ('e4500000-0000-0000-0000-000000000004', 'e4502000-0000-0000-0000-000000000002', 'e4500000-0000-0000-0000-000000000004', 'Foreign Employee', 'foreign-employee@integrity.test', 'staff', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.leave_types (id, business_id, name, code, days_per_year, is_active) VALUES
  ('e4503000-0000-0000-0000-000000000001', 'e4502000-0000-0000-0000-000000000001', 'Annual Leave A', 'INT-A', 10, TRUE),
  ('e4503000-0000-0000-0000-000000000002', 'e4502000-0000-0000-0000-000000000002', 'Annual Leave B', 'INT-B', 10, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.leave_balances (staff_id, leave_type_id, year, total_days, used_days, pending_days)
VALUES
  ('e4500000-0000-0000-0000-000000000002', 'e4503000-0000-0000-0000-000000000001', EXTRACT(YEAR FROM NOW())::INT, 10, 0, 2),
  ('e4500000-0000-0000-0000-000000000001', 'e4503000-0000-0000-0000-000000000001', EXTRACT(YEAR FROM NOW())::INT, 10, 0, 0),
  ('e4500000-0000-0000-0000-000000000004', 'e4503000-0000-0000-0000-000000000002', EXTRACT(YEAR FROM NOW())::INT, 10, 0, 1)
ON CONFLICT (staff_id, leave_type_id, year) DO NOTHING;

INSERT INTO public.leave_requests (id, business_id, staff_id, leave_type_id, start_date, end_date, total_days, reason, status)
VALUES
  ('e4504000-0000-0000-0000-000000000001', 'e4502000-0000-0000-0000-000000000001', 'e4500000-0000-0000-0000-000000000002', 'e4503000-0000-0000-0000-000000000001', CURRENT_DATE + 7, CURRENT_DATE + 8, 2, 'Annual leave', 'pending'),
  ('e4504000-0000-0000-0000-000000000002', 'e4502000-0000-0000-0000-000000000002', 'e4500000-0000-0000-0000-000000000004', 'e4503000-0000-0000-0000-000000000002', CURRENT_DATE + 7, CURRENT_DATE + 7, 1, 'Foreign leave', 'pending'),
  ('e4504000-0000-0000-0000-000000000003', 'e4502000-0000-0000-0000-000000000001', 'e4500000-0000-0000-0000-000000000002', 'e4503000-0000-0000-0000-000000000001', CURRENT_DATE + 9, CURRENT_DATE + 9, 1, 'Null decision negative control', 'pending'),
  ('e4504000-0000-0000-0000-000000000004', 'e4502000-0000-0000-0000-000000000001', 'e4500000-0000-0000-0000-000000000001', 'e4503000-0000-0000-0000-000000000001', CURRENT_DATE + 20, CURRENT_DATE + 20, 1, 'Self approval negative control', 'pending')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.quotes (
  id, business_id, quote_number, client_name, title, items, subtotal, vat_amount, total, valid_until, status
) VALUES
  ('e4505000-0000-0000-0000-000000000001', 'e4502000-0000-0000-0000-000000000001', 'QT-INT-OK', 'Integrity Customer', 'Valid conversion',
   '[{"description":"Service A","quantity":2,"unit_price":100},{"description":"Service B","quantity":1,"unit_price":50}]'::JSONB,
   250, 18.75, 268.75, CURRENT_DATE + 30, 'accepted'),
  ('e4505000-0000-0000-0000-000000000002', 'e4502000-0000-0000-0000-000000000001', 'QT-INT-BAD', 'Integrity Invalid Customer', 'Invalid conversion',
   '[{"description":"Invalid","quantity":0,"unit_price":100}]'::JSONB,
   0, 0, 0, CURRENT_DATE + 30, 'accepted'),
  ('e4505000-0000-0000-0000-000000000003', 'e4502000-0000-0000-0000-000000000002', 'QT-INT-FOREIGN', 'Foreign Customer', 'Foreign conversion',
   '[{"description":"Foreign","quantity":1,"unit_price":100}]'::JSONB,
   100, 0, 100, CURRENT_DATE + 30, 'accepted')
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT tests.business_integrity_set_user('e4500000-0000-0000-0000-000000000001');

-- Leave: approver and requester are different staff identities.
SELECT public.decide_leave_request('e4504000-0000-0000-0000-000000000001', 'approve', NULL);

-- The guarded decision RPC above must remain able to update the balance,
-- but authenticated callers cannot invoke the legacy SECURITY DEFINER helper.
DO $direct_balance$
BEGIN
  BEGIN
    PERFORM public.update_leave_balance(
      'e4500000-0000-0000-0000-000000000002',
      'e4503000-0000-0000-0000-000000000001',
      1,
      'approve'
    );
    RAISE EXCEPTION 'TEST FAIL: authenticated caller changed a leave balance directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok: direct leave-balance RPC execution is denied';
  END;
END
$direct_balance$;

-- Cross-business leave decision must be rejected.
DO $$
BEGIN
  PERFORM public.decide_leave_request('e4504000-0000-0000-0000-000000000002', 'approve', NULL);
  RAISE EXCEPTION 'TEST FAIL: cross-business leave approval was accepted';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'ok: cross-business leave approval rejected';
END;
$$;

DO $
BEGIN
  PERFORM public.decide_leave_request('e4504000-0000-0000-0000-000000000003', NULL, NULL);
  RAISE EXCEPTION 'TEST FAIL: NULL leave decision was accepted';
EXCEPTION WHEN invalid_parameter_value THEN
  RAISE NOTICE 'ok: NULL leave decision rejected';
END;
$;

DO $short_leave_rejection$
BEGIN
  PERFORM public.decide_leave_request(
    'e4504000-0000-0000-0000-000000000003',
    'reject',
    'short'
  );
  RAISE EXCEPTION 'TEST FAIL: short leave rejection reason was accepted';
EXCEPTION WHEN invalid_parameter_value THEN
  IF SQLERRM NOT LIKE '%8 to 1000 characters%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: leave rejection requires a bounded reason';
END
$short_leave_rejection$;

DO $self_leave$
BEGIN
  PERFORM public.approve_leave_request(
    'e4504000-0000-0000-0000-000000000004',
    'e4500000-0000-0000-0000-000000000001',
    'Self approval attempt'
  );
  RAISE EXCEPTION 'TEST FAIL: owner approved their own leave request';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'ok: self-approval through the legacy leave RPC rejected';
END
$self_leave$;

-- Leave submission atomically creates the request, reserves the balance and writes history.
SELECT tests.business_integrity_set_user('e4500000-0000-0000-0000-000000000002');

DO $leave_submission$
DECLARE v_result RECORD;
BEGIN
  SELECT * INTO v_result FROM public.submit_leave_request(
    'e4502000-0000-0000-0000-000000000001',
    'e4503000-0000-0000-0000-000000000001',
    CURRENT_DATE + 14,
    CURRENT_DATE + 15,
    FALSE,
    NULL,
    'Family commitment'
  );
  IF v_result.status <> 'pending' OR v_result.total_days <> 2 OR v_result.pending_days <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: leave submission did not reserve the expected balance';
  END IF;
  RAISE NOTICE 'ok: leave request and pending balance reserved atomically';
END
$leave_submission$;

DO $leave_visibility$
DECLARE
  v_own_count INTEGER;
  v_other_count INTEGER;
BEGIN
  SELECT count(*) INTO v_own_count
  FROM public.leave_requests
  WHERE staff_id = 'e4500000-0000-0000-0000-000000000002';
  SELECT count(*) INTO v_other_count
  FROM public.leave_requests
  WHERE staff_id = 'e4500000-0000-0000-0000-000000000001';
  IF v_own_count < 3 OR v_other_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: employee leave visibility is not claimant-scoped (own %, other %)', v_own_count, v_other_count;
  END IF;
  RAISE NOTICE 'PASS: employee sees own leave requests but not colleagues requests';
END
$leave_visibility$;

DO $overlap$
BEGIN
  PERFORM public.submit_leave_request(
    'e4502000-0000-0000-0000-000000000001',
    'e4503000-0000-0000-0000-000000000001',
    CURRENT_DATE + 14,
    CURRENT_DATE + 15,
    FALSE,
    NULL,
    'Duplicate dates'
  );
  RAISE EXCEPTION 'TEST FAIL: overlapping leave request was accepted';
EXCEPTION WHEN invalid_parameter_value THEN
  RAISE NOTICE 'ok: overlapping leave request rejected';
END
$overlap$;

DO $over_limit$
BEGIN
  PERFORM public.submit_leave_request(
    'e4502000-0000-0000-0000-000000000001',
    'e4503000-0000-0000-0000-000000000001',
    CURRENT_DATE + 30,
    CURRENT_DATE + 36,
    FALSE,
    NULL,
    'Over balance'
  );
  RAISE EXCEPTION 'TEST FAIL: leave request exceeded available balance';
EXCEPTION WHEN invalid_parameter_value THEN
  RAISE NOTICE 'ok: leave request exceeding available balance rejected';
END
$over_limit$;

DO $half_day_range$
BEGIN
  PERFORM public.submit_leave_request(
    'e4502000-0000-0000-0000-000000000001',
    'e4503000-0000-0000-0000-000000000001',
    CURRENT_DATE + 40,
    CURRENT_DATE + 41,
    TRUE,
    'morning',
    'Invalid half day range'
  );
  RAISE EXCEPTION 'TEST FAIL: multi-day half-day request was accepted';
EXCEPTION WHEN invalid_parameter_value THEN
  RAISE NOTICE 'ok: half-day request must cover one day';
END
$half_day_range$;

DO $cross_business_submission$
BEGIN
  PERFORM public.submit_leave_request(
    'e4502000-0000-0000-0000-000000000002',
    'e4503000-0000-0000-0000-000000000002',
    CURRENT_DATE + 45,
    CURRENT_DATE + 45,
    FALSE,
    NULL,
    'Foreign business'
  );
  RAISE EXCEPTION 'TEST FAIL: leave request submitted to another business';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'ok: cross-business leave submission rejected';
END
$cross_business_submission$;

DO $cross_type_submission$
BEGIN
  PERFORM public.submit_leave_request(
    'e4502000-0000-0000-0000-000000000001',
    'e4503000-0000-0000-0000-000000000002',
    CURRENT_DATE + 46,
    CURRENT_DATE + 46,
    FALSE,
    NULL,
    'Foreign leave type'
  );
  RAISE EXCEPTION 'TEST FAIL: cross-business leave type accepted';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'ok: cross-business leave type rejected';
END
$cross_type_submission$;

DO $direct_leave_writes$
BEGIN
  BEGIN
    INSERT INTO public.leave_requests (
      business_id, staff_id, leave_type_id, start_date, end_date, total_days, status
    ) VALUES (
      'e4502000-0000-0000-0000-000000000001',
      'e4500000-0000-0000-0000-000000000002',
      'e4503000-0000-0000-0000-000000000001',
      CURRENT_DATE + 50, CURRENT_DATE + 50, 1, 'pending'
    );
    RAISE EXCEPTION 'TEST FAIL: direct leave request insert was accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok: direct leave request writes denied';
  END;

  BEGIN
    UPDATE public.leave_balances SET pending_days = 999
    WHERE staff_id = 'e4500000-0000-0000-0000-000000000002'
      AND leave_type_id = 'e4503000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: direct leave balance update was accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok: direct leave balance writes denied';
  END;
END
$direct_leave_writes$;

-- Quote conversion: success and a repeat attempt must not create duplicates.
SELECT public.convert_accepted_quote_to_invoice('e4505000-0000-0000-0000-000000000001');

DO $$
BEGIN
  PERFORM public.convert_accepted_quote_to_invoice('e4505000-0000-0000-0000-000000000001');
  RAISE EXCEPTION 'TEST FAIL: already-converted quote was converted twice';
EXCEPTION WHEN invalid_parameter_value THEN
  RAISE NOTICE 'ok: repeated quote conversion rejected';
END;
$$;

-- A malformed item must abort the entire conversion transaction.
DO $$
BEGIN
  PERFORM public.convert_accepted_quote_to_invoice('e4505000-0000-0000-0000-000000000002');
  RAISE EXCEPTION 'TEST FAIL: malformed quote line was accepted';
EXCEPTION WHEN invalid_parameter_value THEN
  RAISE NOTICE 'ok: malformed quote line rejected';
END;
$$;

-- A user cannot convert a quote from another business.
DO $$
BEGIN
  PERFORM public.convert_accepted_quote_to_invoice('e4505000-0000-0000-0000-000000000003');
  RAISE EXCEPTION 'TEST FAIL: cross-business quote conversion was accepted';
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'ok: cross-business quote conversion rejected';
END;
$$;

RESET ROLE;

SELECT tests.business_integrity_assert(
  (SELECT pending_days FROM public.leave_balances WHERE staff_id = 'e4500000-0000-0000-0000-000000000002' AND leave_type_id = 'e4503000-0000-0000-0000-000000000001' AND year = EXTRACT(YEAR FROM NOW())::INT) = 2,
  'leave submission reserves pending days exactly once'
);
SELECT tests.business_integrity_assert(
  (SELECT count(*) FROM public.leave_request_history WHERE action = 'submitted' AND actor_id = 'e4500000-0000-0000-0000-000000000002') = 1,
  'leave submission writes one history record'
);

SELECT tests.business_integrity_assert(
  (SELECT status FROM public.leave_requests WHERE id = 'e4504000-0000-0000-0000-000000000001') = 'approved',
  'leave request status is approved'
);
SELECT tests.business_integrity_assert(
  (SELECT status FROM public.leave_requests WHERE id = 'e4504000-0000-0000-0000-000000000003') = 'pending',
  'invalid NULL decision leaves the request unchanged'
);
SELECT tests.business_integrity_assert(
  (SELECT used_days FROM public.leave_balances WHERE staff_id = 'e4500000-0000-0000-0000-000000000002' AND leave_type_id = 'e4503000-0000-0000-0000-000000000001' AND year = EXTRACT(YEAR FROM NOW())::INT) = 2,
  'requester balance is incremented'
);
SELECT tests.business_integrity_assert(
  (SELECT used_days FROM public.leave_balances WHERE staff_id = 'e4500000-0000-0000-0000-000000000001' AND leave_type_id = 'e4503000-0000-0000-0000-000000000001' AND year = EXTRACT(YEAR FROM NOW())::INT) = 0,
  'approver balance is unchanged'
);
SELECT tests.business_integrity_assert(
  EXISTS (SELECT 1 FROM public.leave_request_history WHERE leave_request_id = 'e4504000-0000-0000-0000-000000000001' AND action = 'approve' AND actor_id = 'e4500000-0000-0000-0000-000000000001'),
  'leave decision history records the approver'
);
SELECT tests.business_integrity_assert(
  (SELECT status FROM public.quotes WHERE id = 'e4505000-0000-0000-0000-000000000001') = 'converted',
  'quote status is converted after successful invoice creation'
);
SELECT tests.business_integrity_assert(
  (SELECT count(*) FROM public.invoices WHERE business_id = 'e4502000-0000-0000-0000-000000000001' AND client_name = 'Integrity Customer') = 1,
  'one invoice header exists for the converted quote'
);
SELECT tests.business_integrity_assert(
  (SELECT count(*) FROM public.invoice_items ii JOIN public.invoices i ON i.id = ii.invoice_id WHERE i.client_name = 'Integrity Customer') = 2,
  'all quote lines are present on the invoice'
);
SELECT tests.business_integrity_assert(
  (SELECT subtotal FROM public.invoices WHERE client_name = 'Integrity Customer') = 250
  AND (SELECT total FROM public.invoices WHERE client_name = 'Integrity Customer') = 268.75,
  'invoice totals are derived from persisted line items plus quote tax'
);
SELECT tests.business_integrity_assert(
  (SELECT status FROM public.quotes WHERE id = 'e4505000-0000-0000-0000-000000000002') = 'accepted'
  AND (SELECT count(*) FROM public.invoices WHERE client_name = 'Integrity Invalid Customer') = 0,
  'failed conversion leaves quote accepted and creates no invoice header'
);

DO $tenant_scope$
DECLARE
  v_leave_definition TEXT;
  v_quote_definition TEXT;
BEGIN
  SELECT pg_get_functiondef('public.decide_leave_request(uuid,text,text)'::regprocedure)
  INTO v_leave_definition;
  SELECT pg_get_functiondef('public.convert_accepted_quote_to_invoice(uuid)'::regprocedure)
  INTO v_quote_definition;

  IF position('business_id = v_target_business' IN lower(v_leave_definition)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: leave actor resolution is not scoped to the request business';
  END IF;
  IF position('business_id = v_quote.business_id' IN lower(v_quote_definition)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: quote actor resolution is not scoped to the quote business';
  END IF;
  RAISE NOTICE 'ok: leave and quote actor resolution is tenant-scoped';
END
$tenant_scope$;

ROLLBACK;
