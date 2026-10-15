-- ============================================
-- Functions write columns that no migration creates (second batch)
-- ============================================
-- Same defect class as the invite/staff-lifecycle closures: a plpgsql body
-- resolves a record field at EXECUTION time, so naming a column that does not
-- exist type-checks, applies cleanly, and then aborts for every caller. A full
-- 457-migration replay applies with zero errors and still carries these.
--
-- Found by auditing every column referenced by a live function against the real
-- schema on a fully-migrated database, then calling the function. Four defects
-- are reachable and confirmed by execution, not by reading source:

-- 1. payments.allocation_status — record_manual_payment INSERTs 19 columns
--    including allocation_status (hardcoded 'unallocated'). The INSERT is the
--    only statement that names it, so every manual payment fails.
--    Confirmed: record_manual_payment('income',100,'cash') -> PAYMENT_RECORD_FAILED
--    (the function's own EXCEPTION handler swallows the 42703 into a generic code).

-- 2. expense_claims.approved_by / approved_at / approver_comments —
--    approve_expense_claim does
--      UPDATE expense_claims SET status='approved', approved_by=..., approved_at=...,
--             approver_comments=..., updated_at=... WHERE id=p_claim_id
--    with no EXCEPTION handler, so the 42703 propagates and expense approval is
--    impossible.
--    Confirmed: approve_expense_claim(...) -> 42703 column "approved_by" does not exist

-- 3. staff_assignments.business_id / assignment_type / ended_at —
--    offboard_staff inserts into and updates staff_assignments using columns the
--    039 table does not have (it has staff_id, department_id, team_id,
--    position_id, role_in_dept, start_date, end_date, is_primary, is_active).
--    `business_id` is also read in the WHERE clause, so the reassignment step
--    cannot run and offboarding aborts before it deactivates the member.

-- 4. staff.sso_connection_id, businesses.plan_expires_at, businesses.billing_cycle
--    — written by provision_sso_user, grant_business_plan and the plan-payment
--    functions (request_plan_payment, confirm_plan_payment, my_payment_request,
--    pending_payment_requests, queue_payment_lifecycle_email,
--    riverways_payment_investigation). Added so the SSO provisioning and plan
--    payment paths can persist the state they already intend to.

-- Additive and idempotent. Sorts last. Nothing is dropped from any function:
-- each column is what the function already means to write. `payments` is
-- reported by the production column probe as DEPLOYMENT_DRIFT, and
-- staff_assignments.business_id is why.
-- ============================================

BEGIN;

-- 1. Manual payment recording ------------------------------------------------
ALTER TABLE public.payments
  ADD COLUMN IF NOT EXISTS allocation_status TEXT;
COMMENT ON COLUMN public.payments.allocation_status IS
  'Ledger allocation state for a manual payment (e.g. unallocated). Written by record_manual_payment.';

-- 2. Expense approval --------------------------------------------------------
ALTER TABLE public.expense_claims
  ADD COLUMN IF NOT EXISTS approved_by       UUID,
  ADD COLUMN IF NOT EXISTS approved_at       TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS approver_comments TEXT;
COMMENT ON COLUMN public.expense_claims.approved_by IS
  'Staff row that approved the claim. Written by approve_expense_claim.';

-- 3. Staff assignments -------------------------------------------------------
ALTER TABLE public.staff_assignments
  ADD COLUMN IF NOT EXISTS business_id     UUID,
  ADD COLUMN IF NOT EXISTS assignment_type TEXT,
  ADD COLUMN IF NOT EXISTS entity_type     TEXT,
  ADD COLUMN IF NOT EXISTS entity_id       UUID,
  ADD COLUMN IF NOT EXISTS assigned_at     TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS ended_at        TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS updated_at      TIMESTAMPTZ;
COMMENT ON COLUMN public.staff_assignments.business_id IS
  'Owning business. Added because offboard_staff reads and writes it.';

-- Backfill business_id from the staff row — the only honest source.
UPDATE public.staff_assignments sa
   SET business_id = s.business_id
  FROM public.staff s
 WHERE sa.staff_id = s.id
   AND sa.business_id IS NULL;

-- Existing rows are active assignments that were never formally ended.
UPDATE public.staff_assignments
   SET assignment_type = COALESCE(assignment_type, 'primary'),
       assigned_at     = COALESCE(assigned_at, start_date, created_at),
       updated_at      = COALESCE(updated_at, created_at)
 WHERE assignment_type IS NULL OR assigned_at IS NULL OR updated_at IS NULL;

-- 4. SSO provisioning + plan payment state -----------------------------------
ALTER TABLE public.staff
  ADD COLUMN IF NOT EXISTS sso_connection_id UUID;
COMMENT ON COLUMN public.staff.sso_connection_id IS
  'SSO connection this member was provisioned through. Written by provision_sso_user.';

ALTER TABLE public.businesses
  ADD COLUMN IF NOT EXISTS plan_expires_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS billing_cycle   TEXT;
COMMENT ON COLUMN public.businesses.plan_expires_at IS
  'End of the current paid plan period. Written by grant_business_plan.';
COMMENT ON COLUMN public.businesses.billing_cycle IS
  'monthly | yearly. Written by the plan payment functions.';

-- Self-asserting: fail loudly if any column these functions need is still absent.
DO $assert$
DECLARE v_missing text;
BEGIN
  SELECT string_agg(x, ', ') INTO v_missing FROM (
    SELECT 'payments.allocation_status' AS x
     WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='payments' AND column_name='allocation_status')
    UNION ALL
    SELECT 'expense_claims.approved_by'
     WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='expense_claims' AND column_name='approved_by')
    UNION ALL
    SELECT 'expense_claims.approved_at'
     WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='expense_claims' AND column_name='approved_at')
    UNION ALL
    SELECT 'expense_claims.approver_comments'
     WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='expense_claims' AND column_name='approver_comments')
    UNION ALL
    SELECT 'staff_assignments.business_id'
     WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='staff_assignments' AND column_name='business_id')
    UNION ALL
    SELECT 'staff_assignments.assignment_type'
     WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='staff_assignments' AND column_name='assignment_type')
    UNION ALL
    SELECT 'staff_assignments.ended_at'
     WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='staff_assignments' AND column_name='ended_at')
    UNION ALL
    SELECT 'staff.sso_connection_id'
     WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='staff' AND column_name='sso_connection_id')
    UNION ALL
    SELECT 'businesses.plan_expires_at'
     WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='businesses' AND column_name='plan_expires_at')
    UNION ALL
    SELECT 'businesses.billing_cycle'
     WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='businesses' AND column_name='billing_cycle')
  ) missing;
  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'columns still missing: %', v_missing;
  END IF;
END
$assert$;

COMMIT;
