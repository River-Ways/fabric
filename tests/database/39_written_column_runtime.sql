-- ============================================
-- 39 — Functions that write columns must actually run
-- ============================================
-- plpgsql resolves a record field at EXECUTION time. A function body naming a
-- column that no migration creates therefore type-checks, applies cleanly and
-- then aborts for every caller. A 457-migration replay applies with zero errors
-- and still carries the defect, so reading the source cannot find it.
--
-- This suite CALLS the functions and asserts the write happened. It found:
--   * record_manual_payment  -> PAYMENT_RECORD_FAILED (payments.allocation_status)
--   * approve_expense_claim  -> 42703 (expense_claims.approved_by)
--   * offboard_staff         -> 42703 (staff_assignments.business_id)
--
-- Each group asserts the user-visible outcome, not the absence of an error.
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/39_written_column_runtime.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_claims(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    CASE WHEN p_user_uuid IS NULL THEN NULL
         ELSE json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text
    END, false);
$$;

DO $fixture$
BEGIN
  INSERT INTO public.organizations (id, name) VALUES ('d0000000-0000-4000-8000-000000000001','WriteOrg')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id)
    VALUES ('d0000000-0000-4000-8000-000000000002','WriteBiz','d0000000-0000-4000-8000-000000000001')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, email, raw_user_meta_data) VALUES
    ('d0000000-0000-4000-8000-000000000003','write.owner@probe.test','{"full_name":"Write Owner"}'::jsonb),
    ('d0000000-0000-4000-8000-000000000004','write.staff@probe.test','{"full_name":"Write Staff"}'::jsonb)
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active) VALUES
    ('d0000000-0000-4000-8000-000000000005','d0000000-0000-4000-8000-000000000002','d0000000-0000-4000-8000-000000000003','Write Owner','Write Owner','write.owner@probe.test','owner','owner',true,true),
    ('d0000000-0000-4000-8000-000000000006','d0000000-0000-4000-8000-000000000002','d0000000-0000-4000-8000-000000000004','Write Staff','Write Staff','write.staff@probe.test','staff','staff',true,true)
    ON CONFLICT (id) DO NOTHING;
END
$fixture$;

-- ---------- GROUP 1: recording a manual payment succeeds ----------
DO $g1$
DECLARE v_res jsonb; v_n int;
BEGIN
  PERFORM tests.set_claims('d0000000-0000-4000-8000-000000000003');

  SELECT public.record_manual_payment('income', 250, 'cash', NULL, 'runtime probe') INTO v_res;

  IF (v_res->>'ok') IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION 'TEST FAIL: recording a manual payment failed: %', v_res;
  END IF;

  SELECT count(*) INTO v_n FROM public.payments
   WHERE business_id = 'd0000000-0000-4000-8000-000000000002'
     AND description = 'runtime probe';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: the payment was reported saved but % row(s) exist', v_n;
  END IF;
  RAISE NOTICE 'ok: a manual payment is recorded and persisted';
END
$g1$;

-- ---------- GROUP 2: approving an expense claim succeeds ----------
DO $g2$
DECLARE v_status text; v_by uuid; v_at timestamptz;
BEGIN
  PERFORM tests.set_claims('d0000000-0000-4000-8000-000000000003');

  INSERT INTO public.expense_claims (id, business_id, staff_id, amount, description, expense_date, status)
  VALUES ('d0000000-0000-4000-8000-000000000010','d0000000-0000-4000-8000-000000000002',
          'd0000000-0000-4000-8000-000000000006', 500, 'runtime probe', current_date, 'pending');

  PERFORM public.approve_expense_claim('d0000000-0000-4000-8000-000000000010',
                                       'd0000000-0000-4000-8000-000000000005', 'ok');

  SELECT status, approved_by, approved_at INTO v_status, v_by, v_at
    FROM public.expense_claims WHERE id = 'd0000000-0000-4000-8000-000000000010';

  IF v_status <> 'approved' THEN
    RAISE EXCEPTION 'TEST FAIL: the claim is % after approval, expected approved', v_status;
  END IF;
  IF v_by IS NULL OR v_at IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: approval was not attributed (approved_by=%, approved_at=%)', v_by, v_at;
  END IF;
  RAISE NOTICE 'ok: an expense claim is approved and the approver is recorded';
END
$g2$;

-- ---------- GROUP 3: offboarding a member completes ----------
DO $g3$
DECLARE v_active boolean; v_at timestamptz; v_reason text;
BEGIN
  PERFORM tests.set_claims('d0000000-0000-4000-8000-000000000003');

  -- an assignment for the member being offboarded
  INSERT INTO public.staff_assignments (business_id, staff_id, assignment_type, is_active)
  VALUES ('d0000000-0000-4000-8000-000000000002','d0000000-0000-4000-8000-000000000006','primary', true)
  ON CONFLICT DO NOTHING;

  PERFORM public.offboard_staff('d0000000-0000-4000-8000-000000000006', NULL, 'runtime probe', now());

  SELECT is_active, deactivated_at, deactivation_reason
    INTO v_active, v_at, v_reason
    FROM public.staff WHERE id = 'd0000000-0000-4000-8000-000000000006';

  IF v_active IS NOT FALSE THEN
    RAISE EXCEPTION 'TEST FAIL: the member is still active after offboarding';
  END IF;
  IF v_at IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: offboarding recorded no timestamp';
  END IF;
  IF v_reason IS DISTINCT FROM 'runtime probe' THEN
    RAISE EXCEPTION 'TEST FAIL: offboarding reason was not recorded (got %)', v_reason;
  END IF;
  RAISE NOTICE 'ok: a member is offboarded, deactivated and attributed';
END
$g3$;

ROLLBACK;
