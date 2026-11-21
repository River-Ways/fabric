-- Regression coverage for the expense claim state machine and tenant boundary.
-- Run after the full migration chain:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/46_expense_claim_transition_rpcs.sql

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text,
    true
  );
$$;
GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.set_user(uuid) TO authenticated;

INSERT INTO auth.users (id, email) VALUES
  ('e6000000-0000-0000-0000-000000000001', 'expense-owner-a@tenant.test'),
  ('e6000000-0000-0000-0000-000000000002', 'expense-staff-a@tenant.test'),
  ('e6000000-0000-0000-0000-000000000004', 'expense-manager-a@tenant.test'),
  ('e6000000-0000-0000-0000-000000000003', 'expense-owner-b@tenant.test')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('e6001000-0000-0000-0000-000000000001', 'Expense tenant A'),
  ('e6001000-0000-0000-0000-000000000002', 'Expense tenant B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('e6002000-0000-0000-0000-000000000001', 'Expense business A', 'e6001000-0000-0000-0000-000000000001'),
  ('e6002000-0000-0000-0000-000000000002', 'Expense business B', 'e6001000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, member_kind, is_active, active
) VALUES
  ('e6000000-0000-0000-0000-000000000001', 'e6002000-0000-0000-0000-000000000001', 'e6000000-0000-0000-0000-000000000001', 'Owner A', 'Owner A', 'expense-owner-a@tenant.test', 'owner', 'owner', true, true),
  ('e6000000-0000-0000-0000-000000000002', 'e6002000-0000-0000-0000-000000000001', 'e6000000-0000-0000-0000-000000000002', 'Staff A', 'Staff A', 'expense-staff-a@tenant.test', 'staff', 'staff', true, true),
  ('e6000000-0000-0000-0000-000000000004', 'e6002000-0000-0000-0000-000000000001', 'e6000000-0000-0000-0000-000000000004', 'Manager A', 'Manager A', 'expense-manager-a@tenant.test', 'manager', 'staff', true, true),
  ('e6000000-0000-0000-0000-000000000003', 'e6002000-0000-0000-0000-000000000002', 'e6000000-0000-0000-0000-000000000003', 'Owner B', 'Owner B', 'expense-owner-b@tenant.test', 'owner', 'owner', true, true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.expense_claims (
  id, business_id, staff_id, amount, description, expense_date, status
) VALUES
  ('e6003000-0000-0000-0000-000000000001', 'e6002000-0000-0000-0000-000000000001', 'e6000000-0000-0000-0000-000000000002', 12500, 'Taxi receipt', CURRENT_DATE, 'pending'),
  ('e6003000-0000-0000-0000-000000000002', 'e6002000-0000-0000-0000-000000000001', 'e6000000-0000-0000-0000-000000000002', 8500, 'Stationery receipt', CURRENT_DATE, 'pending'),
  ('e6003000-0000-0000-0000-000000000003', 'e6002000-0000-0000-0000-000000000002', 'e6000000-0000-0000-0000-000000000003', 9900, 'Other tenant receipt', CURRENT_DATE, 'pending'),
  ('e6003000-0000-0000-0000-000000000004', 'e6002000-0000-0000-0000-000000000001', 'e6000000-0000-0000-0000-000000000002', 4200, 'Manager role guard probe', CURRENT_DATE, 'pending')
ON CONFLICT (id) DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT tests.set_user('e6000000-0000-0000-0000-000000000001');

DO $test$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_denied boolean := false;
  v_invalid_transition boolean := false;
  v_manager_denied boolean := false;
  v_missing_reference_denied boolean := false;
  v_rows integer := 0;
BEGIN
  -- Approval records the actual approver and cannot be replayed.
  v_claim := public.approve_expense_claim(
    'e6003000-0000-0000-0000-000000000001',
    'e6000000-0000-0000-0000-000000000001',
    'Approved for reimbursement'
  );
  IF v_claim.status <> 'approved'
     OR v_claim.approved_by <> 'e6000000-0000-0000-0000-000000000001'
     OR v_claim.approved_at IS NULL
     OR v_claim.approver_comments <> 'Approved for reimbursement' THEN
    RAISE EXCEPTION 'FAIL: approval did not persist actor, timestamp and comment';
  END IF;
  RAISE NOTICE 'PASS: approval audit metadata is persisted';

  BEGIN
    PERFORM public.approve_expense_claim(
      'e6003000-0000-0000-0000-000000000001',
      'e6000000-0000-0000-0000-000000000001',
      NULL
    );
  EXCEPTION WHEN SQLSTATE '55000' THEN
    v_invalid_transition := true;
  END;
  IF NOT v_invalid_transition THEN
    RAISE EXCEPTION 'FAIL: an already-approved claim was approved again';
  END IF;
  RAISE NOTICE 'PASS: duplicate approval is refused';

  -- A reimbursement cannot be recorded without evidence of external payment.
  BEGIN
    PERFORM public.reimburse_expense_claim(
      'e6003000-0000-0000-0000-000000000001',
      'e6000000-0000-0000-0000-000000000001',
      NULL
    );
  EXCEPTION WHEN SQLSTATE '22023' THEN
    v_missing_reference_denied := true;
  END;
  IF NOT v_missing_reference_denied THEN
    RAISE EXCEPTION 'FAIL: reimbursement without a payment reference was accepted';
  END IF;
  RAISE NOTICE 'PASS: reimbursement requires external payment evidence';

  -- Only an approved claim can be marked reimbursed.
  v_claim := public.reimburse_expense_claim(
    'e6003000-0000-0000-0000-000000000001',
    'e6000000-0000-0000-0000-000000000001',
    'BANK-TRANSFER-TEST-001'
  );
  IF v_claim.status <> 'reimbursed'
     OR v_claim.reimbursed_by <> 'e6000000-0000-0000-0000-000000000001'
     OR v_claim.reimbursed_at IS NULL
     OR v_claim.payment_reference <> 'BANK-TRANSFER-TEST-001' THEN
    RAISE EXCEPTION 'FAIL: reimbursement metadata was not persisted';
  END IF;
  RAISE NOTICE 'PASS: reimbursement is recorded with actor and reference';

  -- Rejection requires and persists a reason and actor.
  v_claim := public.reject_expense_claim(
    'e6003000-0000-0000-0000-000000000002',
    'e6000000-0000-0000-0000-000000000001',
    'Receipt is missing required details'
  );
  IF v_claim.status <> 'rejected'
     OR v_claim.rejected_by <> 'e6000000-0000-0000-0000-000000000001'
     OR v_claim.rejected_at IS NULL
     OR v_claim.rejection_reason <> 'Receipt is missing required details' THEN
    RAISE EXCEPTION 'FAIL: rejection reason and actor were not persisted';
  END IF;
  RAISE NOTICE 'PASS: rejection reason and actor are persisted';

  -- Cross-tenant claim IDs cannot be used by a different business.
  BEGIN
    PERFORM public.reject_expense_claim(
      'e6003000-0000-0000-0000-000000000003',
      'e6000000-0000-0000-0000-000000000001',
      'Must not reach another business'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: cross-tenant expense claim rejection was allowed';
  END IF;
  RAISE NOTICE 'PASS: cross-tenant claim transition is denied';

  -- Managers can create expenses but cannot approve/reject/reimburse them.
  PERFORM tests.set_user('e6000000-0000-0000-0000-000000000004');
  BEGIN
    PERFORM public.approve_expense_claim(
      'e6003000-0000-0000-0000-000000000004',
      'e6000000-0000-0000-0000-000000000004',
      NULL
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_manager_denied := true;
  END;
  IF NOT v_manager_denied THEN
    RAISE EXCEPTION 'FAIL: manager was allowed to approve an expense claim';
  END IF;
  RAISE NOTICE 'PASS: manager cannot approve expense claims';

  -- No role can bypass the audited transition RPC by directly changing status.
  v_rows := 0;
  BEGIN
    UPDATE public.expense_claims
       SET status = 'approved'
     WHERE id = 'e6003000-0000-0000-0000-000000000001';
    GET DIAGNOSTICS v_rows = ROW_COUNT;
  EXCEPTION WHEN insufficient_privilege THEN
    v_rows := 0;
  END;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'FAIL: manager directly changed an expense claim status';
  END IF;
  RAISE NOTICE 'PASS: direct expense status updates are blocked';

  -- A member cannot attach their own staff id to a claim in another tenant.
  PERFORM tests.set_user('e6000000-0000-0000-0000-000000000002');
  v_denied := false;
  BEGIN
    INSERT INTO public.expense_claims (
      business_id, staff_id, amount, description, expense_date, status
    ) VALUES (
      'e6002000-0000-0000-0000-000000000002',
      'e6000000-0000-0000-0000-000000000002',
      100, 'Cross-tenant attempt', CURRENT_DATE, 'draft'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: expense claim was created under another business';
  END IF;
  RAISE NOTICE 'PASS: expense creation enforces staff/business consistency';

  -- Staff can read their own claims without gaining tenant-wide visibility.
  v_rows := 0;
  SELECT count(*) INTO v_rows
    FROM public.expense_claims
   WHERE business_id = 'e6002000-0000-0000-0000-000000000001';
  IF v_rows <> 3 THEN
    RAISE EXCEPTION 'FAIL: staff cannot read their own expense claims (visible rows=%)', v_rows;
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.expense_claims
    WHERE id = 'e6003000-0000-0000-0000-000000000003'
  ) THEN
    RAISE EXCEPTION 'FAIL: staff can read another business expense claim';
  END IF;
  RAISE NOTICE 'PASS: staff can read own claims only';
END
$test$;

ROLLBACK;
