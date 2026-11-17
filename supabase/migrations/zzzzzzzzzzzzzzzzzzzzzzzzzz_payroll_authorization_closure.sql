-- Final payroll authorization closure.
--
-- 031/072 left payroll_runs and payroll_items writable by every business
-- member. The frontend's hasPermission() checks are UX only: PostgREST callers
-- can bypass them. Payroll records contain salary, statutory deductions and
-- bank-account details, so membership is not sufficient write authority.
--
-- Keep read access aligned with the application permission matrix
-- (owner/admin/manager); only owner/admin can create, change or delete payroll.
-- Payroll items are additionally required to reference staff in the same
-- business as their parent payroll run.

\set ON_ERROR_STOP on

DO $drop$
DECLARE
  p record;
BEGIN
  FOR p IN
    SELECT schemaname, tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('payroll_runs', 'payroll_items')
  LOOP
    EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, p.tablename);
  END LOOP;
END
$drop$;

ALTER TABLE public.payroll_runs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payroll_items ENABLE ROW LEVEL SECURITY;

-- Loans and loan repayments have no browser-facing application consumer.
-- The legacy membership-only FOR ALL policies let every member mutate loan
-- balances and repayment records. Keep these internal until a role-specific
-- finance workflow is designed; service_role retains operational access.
DO $drop_loan_policies$
DECLARE
  p record;
BEGIN
  FOR p IN
    SELECT tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('loans', 'loan_repayments')
  LOOP
    EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, p.tablename);
  END LOOP;
END
$drop_loan_policies$;

ALTER TABLE public.loans ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.loan_repayments ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.loans, public.loan_repayments FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.loans TO authenticated;

-- The Business Infrastructure screen uses loans. Preserve manager read access
-- and restrict every mutation to owner/admin, matching the finance permission
-- boundary. Repayment rows have no browser consumer and remain service-only.
CREATE POLICY loans_authorized_select
  ON public.loans FOR SELECT TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));

CREATE POLICY loans_authorized_insert
  ON public.loans FOR INSERT TO authenticated
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

CREATE POLICY loans_authorized_update
  ON public.loans FOR UPDATE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

CREATE POLICY loans_authorized_delete
  ON public.loans FOR DELETE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- Bank details are not currently consumed by the application UI. Keep them
-- unavailable to browser-authenticated clients until a separately authorized
-- payment workflow is implemented. Column grants preserve read access to
-- payroll calculations while preventing broad table SELECT from exposing
-- account numbers.
REVOKE SELECT ON TABLE public.payroll_items FROM PUBLIC, anon, authenticated;
GRANT SELECT (
  id, payroll_run_id, staff_id, basic_salary, allowances, overtime, bonuses,
  gross_salary, pension, paye, nhf, nsitf, other_deductions,
  total_deductions, net_salary, created_at
) ON TABLE public.payroll_items TO authenticated;

-- Payroll run reads: owner/admin/manager (matches hasPermission(..., payroll, view)).
CREATE POLICY payroll_runs_authorized_select
  ON public.payroll_runs
  FOR SELECT TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));

-- Only owner/admin have payroll manage/create/edit/delete permissions.
CREATE POLICY payroll_runs_authorized_insert
  ON public.payroll_runs
  FOR INSERT TO authenticated
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

CREATE POLICY payroll_runs_authorized_update
  ON public.payroll_runs
  FOR UPDATE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

CREATE POLICY payroll_runs_authorized_delete
  ON public.payroll_runs
  FOR DELETE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- Payroll items inherit their tenant from payroll_runs. Requiring the linked
-- staff row to share that business prevents cross-business staff_id injection.
CREATE POLICY payroll_items_authorized_select
  ON public.payroll_items
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.payroll_runs pr
      JOIN public.staff s ON s.id = payroll_items.staff_id
      WHERE pr.id = payroll_items.payroll_run_id
        AND s.business_id = pr.business_id
        AND public.has_business_role(pr.business_id, ARRAY['owner', 'admin', 'manager'])
    )
  );

CREATE POLICY payroll_items_authorized_insert
  ON public.payroll_items
  FOR INSERT TO authenticated
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.payroll_runs pr
      JOIN public.staff s ON s.id = payroll_items.staff_id
      WHERE pr.id = payroll_items.payroll_run_id
        AND s.business_id = pr.business_id
        AND public.has_business_role(pr.business_id, ARRAY['owner', 'admin'])
    )
  );

CREATE POLICY payroll_items_authorized_update
  ON public.payroll_items
  FOR UPDATE TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.payroll_runs pr
      JOIN public.staff s ON s.id = payroll_items.staff_id
      WHERE pr.id = payroll_items.payroll_run_id
        AND s.business_id = pr.business_id
        AND public.has_business_role(pr.business_id, ARRAY['owner', 'admin'])
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.payroll_runs pr
      JOIN public.staff s ON s.id = payroll_items.staff_id
      WHERE pr.id = payroll_items.payroll_run_id
        AND s.business_id = pr.business_id
        AND public.has_business_role(pr.business_id, ARRAY['owner', 'admin'])
    )
  );

CREATE POLICY payroll_items_authorized_delete
  ON public.payroll_items
  FOR DELETE TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.payroll_runs pr
      JOIN public.staff s ON s.id = payroll_items.staff_id
      WHERE pr.id = payroll_items.payroll_run_id
        AND s.business_id = pr.business_id
        AND public.has_business_role(pr.business_id, ARRAY['owner', 'admin'])
    )
  );


-- Close legacy membership-only policies on the remaining finance tables.
DO $drop_finance_policies$
DECLARE p record;
BEGIN
  FOR p IN
    SELECT tablename, policyname FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('commissions', 'assets', 'liabilities', 'recurring_expenses')
  LOOP
    EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, p.tablename);
  END LOOP;
END
$drop_finance_policies$;

ALTER TABLE public.commissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.assets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.liabilities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recurring_expenses ENABLE ROW LEVEL SECURITY;

CREATE POLICY commissions_authorized_select ON public.commissions
  FOR SELECT TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));
CREATE POLICY commissions_own_select ON public.commissions
  FOR SELECT TO authenticated
  USING (staff_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid()));
CREATE POLICY commissions_authorized_insert ON public.commissions
  FOR INSERT TO authenticated
  WITH CHECK (
    public.has_business_role(business_id, ARRAY['owner', 'admin'])
    AND (staff_id IS NULL OR EXISTS (
      SELECT 1 FROM public.staff s WHERE s.id = commissions.staff_id AND s.business_id = commissions.business_id
    ))
    AND (approved_by IS NULL OR EXISTS (
      SELECT 1 FROM public.staff s WHERE s.id = commissions.approved_by AND s.business_id = commissions.business_id
    ))
  );
CREATE POLICY commissions_authorized_update ON public.commissions
  FOR UPDATE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (
    public.has_business_role(business_id, ARRAY['owner', 'admin'])
    AND (staff_id IS NULL OR EXISTS (
      SELECT 1 FROM public.staff s WHERE s.id = commissions.staff_id AND s.business_id = commissions.business_id
    ))
    AND (approved_by IS NULL OR EXISTS (
      SELECT 1 FROM public.staff s WHERE s.id = commissions.approved_by AND s.business_id = commissions.business_id
    ))
  );
CREATE POLICY commissions_authorized_delete ON public.commissions
  FOR DELETE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']));

CREATE POLICY assets_authorized_select ON public.assets
  FOR SELECT TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));
CREATE POLICY assets_authorized_insert ON public.assets
  FOR INSERT TO authenticated
  WITH CHECK (
    public.has_business_role(business_id, ARRAY['owner', 'admin'])
    AND (branch_id IS NULL OR EXISTS (
      SELECT 1 FROM public.branches b WHERE b.id = assets.branch_id AND b.business_id = assets.business_id
    ))
    AND (assigned_to IS NULL OR EXISTS (
      SELECT 1 FROM public.staff s WHERE s.id = assets.assigned_to AND s.business_id = assets.business_id
    ))
  );
CREATE POLICY assets_authorized_update ON public.assets
  FOR UPDATE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (
    public.has_business_role(business_id, ARRAY['owner', 'admin'])
    AND (branch_id IS NULL OR EXISTS (
      SELECT 1 FROM public.branches b WHERE b.id = assets.branch_id AND b.business_id = assets.business_id
    ))
    AND (assigned_to IS NULL OR EXISTS (
      SELECT 1 FROM public.staff s WHERE s.id = assets.assigned_to AND s.business_id = assets.business_id
    ))
  );
CREATE POLICY assets_authorized_delete ON public.assets
  FOR DELETE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']));

CREATE POLICY liabilities_authorized_select ON public.liabilities
  FOR SELECT TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));
CREATE POLICY liabilities_authorized_insert ON public.liabilities
  FOR INSERT TO authenticated
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));
CREATE POLICY liabilities_authorized_update ON public.liabilities
  FOR UPDATE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));
CREATE POLICY liabilities_authorized_delete ON public.liabilities
  FOR DELETE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']));

CREATE POLICY recurring_expenses_authorized_select ON public.recurring_expenses
  FOR SELECT TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));
CREATE POLICY recurring_expenses_authorized_insert ON public.recurring_expenses
  FOR INSERT TO authenticated
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));
CREATE POLICY recurring_expenses_authorized_update ON public.recurring_expenses
  FOR UPDATE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));
CREATE POLICY recurring_expenses_authorized_delete ON public.recurring_expenses
  FOR DELETE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']));

DO $verify_finance_policies$
DECLARE v_table text; v_count integer; v_bad text;
BEGIN
  FOR v_table IN SELECT unnest(ARRAY['commissions', 'assets', 'liabilities', 'recurring_expenses'])
  LOOP
    SELECT count(*) INTO v_count FROM pg_policies
    WHERE schemaname = 'public' AND tablename = v_table
      AND policyname LIKE v_table || '_authorized_%';
    IF v_count <> 4 THEN RAISE EXCEPTION 'expected 4 command policies for %, found %', v_table, v_count; END IF;
    SELECT string_agg(policyname || ' (' || cmd || ')', ', ') INTO v_bad
    FROM pg_policies WHERE schemaname = 'public' AND tablename = v_table AND cmd = 'ALL';
    IF v_bad IS NOT NULL THEN RAISE EXCEPTION 'broad FOR ALL policy remains on %: %', v_table, v_bad; END IF;
  END LOOP;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname = 'public'
      AND tablename = 'commissions' AND policyname = 'commissions_own_select' AND cmd = 'SELECT'
  ) THEN RAISE EXCEPTION 'staff own-commission read policy missing'; END IF;
END
$verify_finance_policies$;


-- Branches are visible to all active business roles; only owner/admin may
-- create, update or delete them. A branch manager must belong to its tenant.
DROP POLICY IF EXISTS "Staff can access their business branches" ON public.branches;
DROP POLICY IF EXISTS branches_authorized_select ON public.branches;
DROP POLICY IF EXISTS branches_authorized_insert ON public.branches;
DROP POLICY IF EXISTS branches_authorized_update ON public.branches;
DROP POLICY IF EXISTS branches_authorized_delete ON public.branches;
ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;

CREATE POLICY branches_authorized_select ON public.branches
  FOR SELECT TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager', 'team_lead', 'staff']));
CREATE POLICY branches_authorized_insert ON public.branches
  FOR INSERT TO authenticated
  WITH CHECK (
    public.has_business_role(business_id, ARRAY['owner', 'admin'])
    AND (manager_id IS NULL OR EXISTS (
      SELECT 1 FROM public.staff s WHERE s.id = branches.manager_id AND s.business_id = branches.business_id
    ))
  );
CREATE POLICY branches_authorized_update ON public.branches
  FOR UPDATE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (
    public.has_business_role(business_id, ARRAY['owner', 'admin'])
    AND (manager_id IS NULL OR EXISTS (
      SELECT 1 FROM public.staff s WHERE s.id = branches.manager_id AND s.business_id = branches.business_id
    ))
  );
CREATE POLICY branches_authorized_delete ON public.branches
  FOR DELETE TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- No frontend consumer exists for the legacy many-to-many assignment table.
-- Remove its broad browser grant and policies until a governed workflow ships.
DO $drop_branch_assignment_policies$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'staff_branch_assignments'
  LOOP
    EXECUTE format('DROP POLICY %I ON public.staff_branch_assignments', p.policyname);
  END LOOP;
END
$drop_branch_assignment_policies$;
ALTER TABLE public.staff_branch_assignments ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.staff_branch_assignments FROM PUBLIC, anon, authenticated;

DO $verify_branch_policies$
DECLARE v_count integer; v_bad text;
BEGIN
  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'branches'
    AND policyname LIKE 'branches_authorized_%';
  IF v_count <> 4 THEN RAISE EXCEPTION 'expected 4 branch policies, found %', v_count; END IF;
  SELECT string_agg(policyname || ' (' || cmd || ')', ', ') INTO v_bad
  FROM pg_policies WHERE schemaname = 'public' AND tablename = 'branches' AND cmd = 'ALL';
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION 'broad branch FOR ALL policy remains: %', v_bad; END IF;
END
$verify_branch_policies$;

-- Fail the migration if a broad legacy policy survives or an expected command
-- boundary is missing. The dedicated SQL suite repeats these checks after the
-- complete migration chain.
DO $verify$
DECLARE
  v_count integer;
  v_bad text;
BEGIN
  SELECT count(*) INTO v_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'payroll_runs'
    AND policyname LIKE 'payroll_runs_authorized_%';
  IF v_count <> 4 THEN
    RAISE EXCEPTION 'expected 4 payroll_runs authorization policies, found %', v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'payroll_items'
    AND policyname LIKE 'payroll_items_authorized_%';
  IF v_count <> 4 THEN
    RAISE EXCEPTION 'expected 4 payroll_items authorization policies, found %', v_count;
  END IF;

  SELECT string_agg(format('%s.%s (%s)', tablename, policyname, cmd), ', ')
    INTO v_bad
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename IN ('payroll_runs', 'payroll_items')
    AND cmd = 'ALL';
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'broad FOR ALL payroll policies remain: %', v_bad;
  END IF;
END
$verify$;
