-- Expense claim approval is a guarded, atomic state transition with a durable decision record.
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('e5100000-0000-0000-0000-000000000001', 'expense-owner@integrity.test'),
  ('e5100000-0000-0000-0000-000000000002', 'expense-requester@integrity.test'),
  ('e5100000-0000-0000-0000-000000000003', 'expense-staff@integrity.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name)
VALUES ('e5101000-0000-0000-0000-000000000001', 'Expense Integrity Org')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id)
VALUES ('e5102000-0000-0000-0000-000000000001', 'Expense Integrity Business', 'e5101000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
VALUES
  ('e5100000-0000-0000-0000-000000000001', 'e5102000-0000-0000-0000-000000000001', 'e5100000-0000-0000-0000-000000000001', 'Expense Owner', 'Expense Owner', 'expense-owner@integrity.test', 'owner', 'owner', TRUE, TRUE),
  ('e5100000-0000-0000-0000-000000000002', 'e5102000-0000-0000-0000-000000000001', 'e5100000-0000-0000-0000-000000000002', 'Expense Requester', 'Expense Requester', 'expense-requester@integrity.test', 'staff', 'staff', TRUE, TRUE),
  ('e5100000-0000-0000-0000-000000000003', 'e5102000-0000-0000-0000-000000000001', 'e5100000-0000-0000-0000-000000000003', 'Expense Staff', 'Expense Staff', 'expense-staff@integrity.test', 'staff', 'staff', TRUE, TRUE)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.expense_claims (
  id, business_id, staff_id, amount, currency, description, status, expense_date
) VALUES
  ('e5103000-0000-0000-0000-000000000001', 'e5102000-0000-0000-0000-000000000001', 'e5100000-0000-0000-0000-000000000002', 125.50, 'NGN', 'Atomic approval claim', 'pending', CURRENT_DATE),
  ('e5103000-0000-0000-0000-000000000002', 'e5102000-0000-0000-0000-000000000001', 'e5100000-0000-0000-0000-000000000001', 50, 'NGN', 'Self approval must fail', 'pending', CURRENT_DATE),
  ('e5103000-0000-0000-0000-000000000003', 'e5102000-0000-0000-0000-000000000001', 'e5100000-0000-0000-0000-000000000002', 75, 'NGN', 'Null decision must fail', 'pending', CURRENT_DATE)
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  json_build_object('sub', 'e5100000-0000-0000-0000-000000000001', 'role', 'authenticated')::TEXT, FALSE);

SELECT * FROM public.decide_expense_claim(
  'e5103000-0000-0000-0000-000000000001', 'approve', NULL
);

DO $self$
BEGIN
  PERFORM public.decide_expense_claim(
    'e5103000-0000-0000-0000-000000000002', 'approve', NULL
  );
  RAISE EXCEPTION 'TEST FAIL: requester approved their own claim';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%cannot approve or reject your own%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: self-approval rejected';
END
$self$;
DO $null_decision$
BEGIN
  PERFORM public.decide_expense_claim(
    'e5103000-0000-0000-0000-000000000003', NULL, NULL
  );
  RAISE EXCEPTION 'TEST FAIL: NULL decision was accepted as a rejection';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%Decision must be approve or reject%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: NULL decision rejected';
END
$null_decision$;

DO $write_guard$
BEGIN
  BEGIN
    UPDATE public.expense_claims SET status = 'reimbursed'
    WHERE id = 'e5103000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: authenticated client changed claim status directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: authenticated clients cannot bypass the decision RPC';
  END;

  BEGIN
    DELETE FROM public.expense_claims
    WHERE id = 'e5103000-0000-0000-0000-000000000001';
    RAISE EXCEPTION 'TEST FAIL: authenticated client deleted an expense claim directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: authenticated clients cannot delete expense claims directly';
  END;
END
$write_guard$;

RESET ROLE;

DO $audit$
DECLARE v_status TEXT; v_approver UUID; v_action_count INTEGER; v_claimant UUID;
BEGIN
  SELECT status, approved_by INTO v_status, v_approver
  FROM public.expense_claims
  WHERE id = 'e5103000-0000-0000-0000-000000000001';
  SELECT count(*) INTO v_action_count
  FROM public.expense_claim_actions
  WHERE claim_id = 'e5103000-0000-0000-0000-000000000001'
    AND decision = 'approved'
    AND actor_id = 'e5100000-0000-0000-0000-000000000001';
  SELECT claimant_staff_id INTO v_claimant
  FROM public.expense_claim_actions
  WHERE claim_id = 'e5103000-0000-0000-0000-000000000001'
    AND decision = 'approved'
    AND actor_id = 'e5100000-0000-0000-0000-000000000001'
  LIMIT 1;
  IF v_status <> 'approved' OR v_approver <> 'e5100000-0000-0000-0000-000000000001'
     OR v_action_count <> 1 OR v_claimant <> 'e5100000-0000-0000-0000-000000000002' THEN
    RAISE EXCEPTION 'TEST FAIL: expense approval state and audit did not commit together';
  END IF;
  RAISE NOTICE 'PASS: expense approval state, actor and audit record agree';
END
$audit$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  json_build_object('sub', 'e5100000-0000-0000-0000-000000000003', 'role', 'authenticated')::TEXT, FALSE);
DO $role$
BEGIN
  PERFORM public.decide_expense_claim(
    'e5103000-0000-0000-0000-000000000002', 'reject', 'not authorized'
  );
  RAISE EXCEPTION 'TEST FAIL: ordinary staff decided an expense claim';
EXCEPTION WHEN raise_exception THEN
  IF SQLERRM NOT LIKE '%Only an owner, admin, or manager%' THEN RAISE; END IF;
  RAISE NOTICE 'PASS: ordinary staff cannot decide expense claims';
END
$role$;
DO $audit_visibility$
DECLARE v_count INTEGER; v_claim_count INTEGER;
BEGIN
  SELECT count(*) INTO v_count FROM public.expense_claim_actions
  WHERE claim_id = 'e5103000-0000-0000-0000-000000000001';
  SELECT count(*) INTO v_claim_count FROM public.expense_claims
  WHERE id = 'e5103000-0000-0000-0000-000000000001';
  IF v_count <> 0 OR v_claim_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: unrelated staff can read another employee claim or audit';
  END IF;
  RAISE NOTICE 'PASS: unrelated staff cannot read another employee claim or audit';
END
$audit_visibility$;

SELECT set_config('request.jwt.claims',
  json_build_object('sub', 'e5100000-0000-0000-0000-000000000002', 'role', 'authenticated')::TEXT, FALSE);
DO $claimant_visibility$
DECLARE v_count INTEGER;
BEGIN
  SELECT count(*) INTO v_count FROM public.expense_claim_actions
  WHERE claim_id = 'e5103000-0000-0000-0000-000000000001';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: claimant cannot read their own claim audit';
  END IF;
  RAISE NOTICE 'PASS: claimant can read their own claim audit';
END
$claimant_visibility$;

RESET ROLE;

ROLLBACK;
