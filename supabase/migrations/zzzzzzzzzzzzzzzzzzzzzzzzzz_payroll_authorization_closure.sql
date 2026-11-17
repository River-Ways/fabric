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
