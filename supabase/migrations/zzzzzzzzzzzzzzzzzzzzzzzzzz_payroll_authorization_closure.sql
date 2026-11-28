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


-- ============================================================================
-- TIME ENTRY + TIMESHEET AUTHORIZATION CLOSURE
-- ============================================================================
-- The legacy 018/998 policies granted business-wide writes, while 055's
-- timesheets_manageable_by_business was an unscoped FOR ALL policy. The
-- SECURITY DEFINER submit RPC also trusted a caller-supplied submitter id.
-- Keep staff self-service (timer + own timesheet submission) but move the
-- authority decision into the database and lock submitted entries.

DO $drop_time_policies$
DECLARE p record;
BEGIN
  FOR p IN
    SELECT tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('time_entries', 'timesheets')
  LOOP
    EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, p.tablename);
  END LOOP;
END
$drop_time_policies$;

ALTER TABLE public.time_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.timesheets ENABLE ROW LEVEL SECURITY;

-- Time-entry data is readable by its owner and business management. Browser
-- clients may only update the timesheet link; timer writes use guarded RPCs.
REVOKE ALL ON TABLE public.time_entries FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.time_entries TO authenticated;

CREATE POLICY time_entries_self_select ON public.time_entries
  FOR SELECT TO authenticated
  USING (staff_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid()));
CREATE POLICY time_entries_management_select ON public.time_entries
  FOR SELECT TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));
-- Timesheet entry attachment is performed only by submit_timesheet SECURITY DEFINER RPC.


-- Timesheets: staff can read and maintain only their own draft/reopened sheet;
-- owner/admin/manager can read business sheets, but decisions use the guarded
-- decide_timesheet RPC (never direct table writes).
REVOKE ALL ON TABLE public.timesheets FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.timesheets TO authenticated;
GRANT INSERT (business_id, staff_id, week_start, week_end, status)
  ON TABLE public.timesheets TO authenticated;
GRANT UPDATE (business_id, staff_id, week_start, week_end, status)
  ON TABLE public.timesheets TO authenticated;

CREATE POLICY timesheets_self_select_authorized ON public.timesheets
  FOR SELECT TO authenticated
  USING (staff_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid()));
CREATE POLICY timesheets_management_select_authorized ON public.timesheets
  FOR SELECT TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));
CREATE POLICY timesheets_self_insert_draft ON public.timesheets
  FOR INSERT TO authenticated
  WITH CHECK (
    status = 'draft'
    AND week_end >= week_start
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = timesheets.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = timesheets.business_id
        AND COALESCE(s.is_active, s.active, true)
    )
  );
CREATE POLICY timesheets_self_update_draft ON public.timesheets
  FOR UPDATE TO authenticated
  USING (
    status IN ('draft', 'reopened')
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = timesheets.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = timesheets.business_id
        AND COALESCE(s.is_active, s.active, true)
    )
  )
  WITH CHECK (
    status IN ('draft', 'reopened')
    AND week_end >= week_start
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = timesheets.staff_id
        AND s.user_id = auth.uid()
        AND s.business_id = timesheets.business_id
        AND COALESCE(s.is_active, s.active, true)
    )
  );

-- The totals calculator is an internal helper; only the trigger/RPC owner and
-- service role should call it directly. The trigger remains functional.
REVOKE ALL ON FUNCTION public.recompute_timesheet_totals(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.recompute_timesheet_totals(UUID) TO service_role;
REVOKE ALL ON FUNCTION public.timesheet_recompute_on_entry_change() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.timesheet_recompute_on_entry_change() TO service_role;

DO $verify_time_policies$
DECLARE v_count integer; v_bad text;
BEGIN
  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'time_entries'
    AND policyname IN ('time_entries_self_select', 'time_entries_management_select');
  IF v_count <> 2 THEN RAISE EXCEPTION 'expected 2 time_entries policies, found %', v_count; END IF;
  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'timesheets'
    AND policyname IN ('timesheets_self_select_authorized', 'timesheets_management_select_authorized', 'timesheets_self_insert_draft', 'timesheets_self_update_draft');
  IF v_count <> 4 THEN RAISE EXCEPTION 'expected 4 timesheets policies, found %', v_count; END IF;
  SELECT string_agg(tablename || '.' || policyname, ', ') INTO v_bad
  FROM pg_policies
  WHERE schemaname = 'public' AND tablename IN ('time_entries', 'timesheets') AND cmd = 'ALL';
  IF v_bad IS NOT NULL THEN RAISE EXCEPTION 'broad time policy remains: %', v_bad; END IF;
END
$verify_time_policies$;


-- Recompute both sides when an entry is moved/unlinked during an editable
-- draft. The original trigger refreshed only NEW.timesheet_id and could leave
-- the previous sheet's totals stale.
CREATE OR REPLACE FUNCTION public.timesheet_recompute_on_entry_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $trigger$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.timesheet_id IS NOT NULL THEN
      PERFORM public.recompute_timesheet_totals(OLD.timesheet_id);
    END IF;
    RETURN OLD;
  END IF;

  IF TG_OP = 'UPDATE'
     AND OLD.timesheet_id IS NOT NULL
     AND OLD.timesheet_id IS DISTINCT FROM NEW.timesheet_id THEN
    PERFORM public.recompute_timesheet_totals(OLD.timesheet_id);
  END IF;
  IF NEW.timesheet_id IS NOT NULL THEN
    PERFORM public.recompute_timesheet_totals(NEW.timesheet_id);
  END IF;
  RETURN NEW;
END;
$trigger$;

REVOKE ALL ON FUNCTION public.timesheet_recompute_on_entry_change() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.timesheet_recompute_on_entry_change() TO service_role;


-- Browser clients never edit time-entry rows directly. All timer/manual-entry
-- writes are mediated by the authenticated, self-scoped RPCs below.
DROP POLICY IF EXISTS time_entries_attach_own_editable_timesheet ON public.time_entries;
REVOKE UPDATE ON TABLE public.time_entries FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.start_time_tracking(
  p_description TEXT DEFAULT NULL,
  p_task_id UUID DEFAULT NULL,
  p_project_id UUID DEFAULT NULL,
  p_tags TEXT[] DEFAULT '{}'
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $start$
DECLARE
  v_staff RECORD;
  v_entry_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.id, s.business_id INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;
  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Active staff membership required' USING ERRCODE = '42501';
  END IF;
  IF p_task_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.tasks t WHERE t.id = p_task_id AND t.business_id = v_staff.business_id
  ) THEN
    RAISE EXCEPTION 'Task does not belong to your business' USING ERRCODE = '42501';
  END IF;
  IF p_project_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.projects p WHERE p.id = p_project_id AND p.business_id = v_staff.business_id
  ) THEN
    RAISE EXCEPTION 'Project does not belong to your business' USING ERRCODE = '42501';
  END IF;

  UPDATE public.time_entries
  SET status = 'stopped', end_time = NOW()
  WHERE staff_id = v_staff.id AND business_id = v_staff.business_id AND status = 'active';

  INSERT INTO public.time_entries (business_id, staff_id, task_id, project_id, description, tags)
  VALUES (v_staff.business_id, v_staff.id, p_task_id, p_project_id, p_description, COALESCE(p_tags, '{}'::text[]))
  RETURNING id INTO v_entry_id;
  RETURN v_entry_id;
END;
$start$;

CREATE OR REPLACE FUNCTION public.stop_time_tracking()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $stop$
DECLARE
  v_staff_id UUID;
  v_duration INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.id INTO v_staff_id FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;
  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Active staff membership required' USING ERRCODE = '42501';
  END IF;
  UPDATE public.time_entries
  SET status = 'stopped', end_time = NOW()
  WHERE staff_id = v_staff_id AND status = 'active'
  RETURNING EXTRACT(EPOCH FROM (NOW() - start_time)) / 60 INTO v_duration;
  RETURN COALESCE(v_duration, 0)::INTEGER;
END;
$stop$;

CREATE OR REPLACE FUNCTION public.get_active_time_entry()
RETURNS public.time_entries
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $active$
DECLARE
  v_staff_id UUID;
  v_result public.time_entries;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.id INTO v_staff_id FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;
  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Active staff membership required' USING ERRCODE = '42501';
  END IF;
  SELECT te.* INTO v_result FROM public.time_entries te
  WHERE te.staff_id = v_staff_id AND te.status = 'active'
  ORDER BY te.start_time DESC LIMIT 1;
  RETURN v_result;
END;
$active$;

CREATE OR REPLACE FUNCTION public.add_manual_time_entry(
  p_description TEXT,
  p_start_time TIMESTAMPTZ,
  p_end_time TIMESTAMPTZ,
  p_billable BOOLEAN DEFAULT TRUE,
  p_tags TEXT[] DEFAULT '{}'
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $manual$
DECLARE
  v_staff RECORD;
  v_entry_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.id, s.business_id INTO v_staff FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;
  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Active staff membership required' USING ERRCODE = '42501';
  END IF;
  IF p_start_time IS NULL OR p_end_time IS NULL OR p_end_time <= p_start_time THEN
    RAISE EXCEPTION 'Manual time entry requires a positive time range';
  END IF;
  IF p_end_time - p_start_time > INTERVAL '24 hours' THEN
    RAISE EXCEPTION 'Manual time entry cannot exceed 24 hours';
  END IF;

  INSERT INTO public.time_entries (
    business_id, staff_id, description, start_time, end_time,
    is_manual, billable, tags, status
  )
  VALUES (
    v_staff.business_id, v_staff.id, p_description, p_start_time, p_end_time,
    TRUE, COALESCE(p_billable, TRUE), COALESCE(p_tags, '{}'::text[]), 'stopped'
  )
  RETURNING id INTO v_entry_id;
  RETURN v_entry_id;
END;
$manual$;

REVOKE ALL ON FUNCTION public.start_time_tracking(TEXT, UUID, UUID, TEXT[]) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.stop_time_tracking() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_active_time_entry() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.add_manual_time_entry(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_time_tracking(TEXT, UUID, UUID, TEXT[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.stop_time_tracking() TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_active_time_entry() TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_manual_time_entry(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT[]) TO authenticated;

-- Remove the earlier column-level link grant as well as table-level UPDATE.
REVOKE UPDATE (timesheet_id) ON TABLE public.time_entries FROM PUBLIC, anon, authenticated;

-- Final assertion after direct browser UPDATE is revoked: only the two read
-- policies remain on time_entries.
DO $verify_final_time_policies$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'time_entries';
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'expected exactly two time_entries read policies after lockdown, found %', v_count;
  END IF;
  IF has_any_column_privilege('authenticated', 'public.time_entries', 'UPDATE') THEN
    RAISE EXCEPTION 'authenticated still has column-level time_entries UPDATE';
  END IF;
END
$verify_final_time_policies$;


-- Pin the totals helper's namespace even when called by an internal role.
CREATE OR REPLACE FUNCTION public.recompute_timesheet_totals(p_timesheet_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $totals$
DECLARE
  mins INTEGER;
  bill_mins INTEGER;
BEGIN
  SELECT COALESCE(SUM(
    COALESCE(manual_minutes,
      CASE WHEN end_time IS NOT NULL
        THEN (EXTRACT(EPOCH FROM (end_time - start_time)) / 60)::INTEGER
        ELSE 0 END)
  ), 0)
  INTO mins
  FROM public.time_entries
  WHERE timesheet_id = p_timesheet_id AND status <> 'discarded';

  SELECT COALESCE(SUM(
    CASE WHEN billable THEN
      COALESCE(manual_minutes,
        CASE WHEN end_time IS NOT NULL
          THEN (EXTRACT(EPOCH FROM (end_time - start_time)) / 60)::INTEGER
          ELSE 0 END)
    ELSE 0 END
  ), 0)
  INTO bill_mins
  FROM public.time_entries
  WHERE timesheet_id = p_timesheet_id AND status <> 'discarded';

  UPDATE public.timesheets
  SET total_minutes = mins, billable_minutes = bill_mins
  WHERE id = p_timesheet_id;
END;
$totals$;

REVOKE ALL ON FUNCTION public.recompute_timesheet_totals(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.recompute_timesheet_totals(UUID) TO service_role;


-- Pass the browser's exact local-week instants to the server. DATE-to-
-- timestamptz casts use the database timezone (often UTC) and can otherwise
-- shift the first/last local day for users outside UTC.
DROP FUNCTION IF EXISTS public.submit_timesheet(UUID, UUID);

CREATE OR REPLACE FUNCTION public.submit_timesheet(
  p_timesheet_id UUID,
  p_submitter_id UUID,
  p_start_at TIMESTAMPTZ,
  p_end_at TIMESTAMPTZ
)
RETURNS TABLE(id UUID, status TEXT, approval_id UUID)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $submit$
DECLARE
  ts RECORD;
  v_staff RECORD;
  appr_id UUID;
  v_week_start_utc TIMESTAMPTZ;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_start_at IS NULL OR p_end_at IS NULL
     OR p_end_at <= p_start_at
     OR ABS(EXTRACT(EPOCH FROM (p_end_at - p_start_at)) - 604800) > 1 THEN
    RAISE EXCEPTION 'Invalid timesheet timestamp range';
  END IF;

  SELECT s.id, s.business_id, s.role INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;
  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;
  IF p_submitter_id IS NOT NULL AND p_submitter_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT t.* INTO ts
  FROM public.timesheets t
  WHERE t.id = p_timesheet_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found' USING ERRCODE = 'P0002';
  END IF;
  IF ts.staff_id IS DISTINCT FROM v_staff.id
     OR ts.business_id IS DISTINCT FROM v_staff.business_id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;
  IF ts.status NOT IN ('draft', 'reopened') THEN
    RAISE EXCEPTION 'Timesheet is not in a submittable state';
  END IF;
  IF ts.week_end <> ts.week_start + 6 THEN
    RAISE EXCEPTION 'Invalid timesheet calendar week';
  END IF;
  v_week_start_utc := ts.week_start::timestamp AT TIME ZONE 'UTC';
  -- Local midnight can map only to UTC-14h through UTC+12h globally.
  IF p_start_at < v_week_start_utc - INTERVAL '14 hours'
     OR p_start_at > v_week_start_utc + INTERVAL '12 hours' THEN
    RAISE EXCEPTION 'Submitted timestamp range does not match the timesheet week';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.time_entries te
    WHERE te.staff_id = v_staff.id
      AND te.business_id = v_staff.business_id
      AND te.start_time >= p_start_at
      AND te.start_time < p_end_at
      AND te.status <> 'discarded'
  ) THEN
    RAISE EXCEPTION 'No eligible time entries in the submitted week';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.time_entries te
    WHERE te.staff_id = v_staff.id
      AND te.business_id = v_staff.business_id
      AND te.start_time >= p_start_at
      AND te.start_time < p_end_at
      AND te.status <> 'discarded'
      AND te.timesheet_id IS NOT NULL
      AND te.timesheet_id <> p_timesheet_id
  ) THEN
    RAISE EXCEPTION 'One or more entries are already assigned to another timesheet';
  END IF;

  UPDATE public.time_entries te
  SET timesheet_id = p_timesheet_id,
      status = 'stopped',
      end_time = COALESCE(te.end_time, NOW())
  WHERE te.staff_id = v_staff.id
    AND te.business_id = v_staff.business_id
    AND te.start_time >= p_start_at
    AND te.start_time < p_end_at
    AND te.status <> 'discarded'
    AND (te.timesheet_id IS NULL OR te.timesheet_id = p_timesheet_id);

  PERFORM public.recompute_timesheet_totals(p_timesheet_id);

  INSERT INTO public.approvals (
    business_id, entity_type, entity_id, requester_id,
    current_step, total_steps, status, description
  )
  VALUES (
    ts.business_id, 'timesheet', ts.id, v_staff.id, 1, 1, 'pending',
    'Timesheet ' || ts.week_start || ' to ' || ts.week_end
  )
  RETURNING id INTO appr_id;

  UPDATE public.timesheets t
  SET status = 'submitted',
      submitted_at = NOW(),
      approval_id = appr_id
  WHERE t.id = p_timesheet_id;

  RETURN QUERY
    SELECT t.id, t.status, t.approval_id
    FROM public.timesheets t
    WHERE t.id = p_timesheet_id;
END;
$submit$;

REVOKE ALL ON FUNCTION public.submit_timesheet(UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_timesheet(UUID, UUID, TIMESTAMPTZ, TIMESTAMPTZ) TO authenticated;


-- ============================================================================
-- TIME-OFF REQUEST AUTHORIZATION
-- ============================================================================
-- The legacy 018 policies allowed broad manager updates and the SECURITY
-- DEFINER approve/deny RPCs trusted any caller. There is no direct UI mutation
-- consumer, so browser clients read their own requests (or management scope)
-- and all writes go through authenticated, tenant-scoped RPCs.

DO $drop_time_off_policies$
DECLARE p record;
BEGIN
  FOR p IN
    SELECT policyname FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'time_off_requests'
  LOOP
    EXECUTE format('DROP POLICY %I ON public.time_off_requests', p.policyname);
  END LOOP;
END
$drop_time_off_policies$;

ALTER TABLE public.time_off_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.time_off_requests FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.time_off_requests TO authenticated;

CREATE POLICY time_off_requests_self_select
  ON public.time_off_requests FOR SELECT TO authenticated
  USING (staff_id IN (SELECT s.id FROM public.staff s WHERE s.user_id = auth.uid()));
CREATE POLICY time_off_requests_management_select
  ON public.time_off_requests FOR SELECT TO authenticated
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin', 'manager']));

CREATE OR REPLACE FUNCTION public.request_time_off(
  p_leave_type TEXT,
  p_start_date DATE,
  p_end_date DATE,
  p_reason TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $request$
DECLARE
  v_staff RECORD;
  v_request_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.id, s.business_id INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;
  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Active staff membership required' USING ERRCODE = '42501';
  END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date < p_start_date THEN
    RAISE EXCEPTION 'Invalid time-off date range';
  END IF;
  IF p_end_date - p_start_date > 366 THEN
    RAISE EXCEPTION 'Time-off request cannot exceed 367 calendar days';
  END IF;

  INSERT INTO public.time_off_requests (
    business_id, staff_id, leave_type, start_date, end_date, total_days, reason
  )
  VALUES (
    v_staff.business_id, v_staff.id, p_leave_type, p_start_date, p_end_date,
    p_end_date - p_start_date + 1, p_reason
  )
  RETURNING id INTO v_request_id;
  RETURN v_request_id;
END;
$request$;

CREATE OR REPLACE FUNCTION public.approve_time_off(p_request_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $approve$
DECLARE
  v_staff RECORD;
  v_request RECORD;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.id, s.business_id, s.role INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;
  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;
  SELECT r.id, r.business_id, r.staff_id, r.status INTO v_request
  FROM public.time_off_requests r
  WHERE r.id = p_request_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Time-off request not found' USING ERRCODE = 'P0002'; END IF;
  IF v_request.business_id IS DISTINCT FROM v_staff.business_id
     OR v_staff.role NOT IN ('owner', 'admin', 'manager')
     OR v_request.staff_id = v_staff.id THEN
    RAISE EXCEPTION 'Not authorized to approve this request' USING ERRCODE = '42501';
  END IF;
  IF v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending time-off requests can be approved';
  END IF;
  UPDATE public.time_off_requests
  SET status = 'approved', approved_by = v_staff.id, approved_at = NOW()
  WHERE id = p_request_id;
END;
$approve$;

CREATE OR REPLACE FUNCTION public.deny_time_off(p_request_id UUID, p_reason TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $deny$
DECLARE
  v_staff RECORD;
  v_request RECORD;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  SELECT s.id, s.business_id, s.role INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;
  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;
  SELECT r.id, r.business_id, r.staff_id, r.status INTO v_request
  FROM public.time_off_requests r
  WHERE r.id = p_request_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Time-off request not found' USING ERRCODE = 'P0002'; END IF;
  IF v_request.business_id IS DISTINCT FROM v_staff.business_id
     OR v_staff.role NOT IN ('owner', 'admin', 'manager')
     OR v_request.staff_id = v_staff.id THEN
    RAISE EXCEPTION 'Not authorized to deny this request' USING ERRCODE = '42501';
  END IF;
  IF v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending time-off requests can be denied';
  END IF;
  UPDATE public.time_off_requests
  SET status = 'denied', denial_reason = p_reason,
      approved_by = v_staff.id, approved_at = NOW()
  WHERE id = p_request_id;
END;
$deny$;

REVOKE ALL ON FUNCTION public.request_time_off(TEXT, DATE, DATE, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.approve_time_off(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.deny_time_off(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.request_time_off(TEXT, DATE, DATE, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_time_off(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.deny_time_off(UUID, TEXT) TO authenticated;

DO $verify_time_off$
DECLARE v_count integer; v_bad text;
BEGIN
  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'time_off_requests'
    AND policyname IN ('time_off_requests_self_select', 'time_off_requests_management_select');
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'expected two time-off read policies, found %', v_count;
  END IF;
  SELECT string_agg(policyname || ' (' || cmd || ')', ', ') INTO v_bad
  FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'time_off_requests' AND cmd = 'ALL';
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'broad time-off policy remains: %', v_bad;
  END IF;
END
$verify_time_off$;


-- Daily summaries are read by the Time Tracking page; writes are produced by
-- the internal summary job. The legacy broad grant from 998 is not needed.
REVOKE ALL ON TABLE public.daily_time_summaries FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.daily_time_summaries TO authenticated;

-- No application code calls the legacy range-report helper. Keep it internal
-- until a dedicated caller contract is implemented; the UI reads through the
-- row-scoped table policy instead.
REVOKE ALL ON FUNCTION public.get_time_entries_range(DATE, DATE) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_time_entries_range(DATE, DATE) TO service_role;

-- The summary refresh is a scheduled/internal write path, not a browser RPC.
REVOKE ALL ON FUNCTION public.update_daily_summary(DATE) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_daily_summary(DATE) TO service_role;


-- The time_blocks table has no frontend consumer (confirmed by the schema
-- manifest and code search). Remove its legacy self/business FOR ALL policies
-- and keep it internal until a supported scheduling workflow is introduced.
DO $drop_time_block_policies$
DECLARE p record;
BEGIN
  FOR p IN
    SELECT policyname FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'time_blocks'
  LOOP
    EXECUTE format('DROP POLICY %I ON public.time_blocks', p.policyname);
  END LOOP;
END
$drop_time_block_policies$;
ALTER TABLE public.time_blocks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.time_blocks FROM PUBLIC, anon, authenticated;
REVOKE ALL (id, business_id, staff_id, name, description, start_time, end_time, days_of_week, start_date, end_date, task_id, project_id, is_active, created_at, updated_at)
  ON TABLE public.time_blocks FROM PUBLIC, anon, authenticated;

-- The legacy parameterized helper accepts an arbitrary staff ID and is not
-- called by application code. Keep it service-only; the zero-argument,
-- auth.uid()-scoped helper remains the browser-facing active-entry read.
REVOKE ALL ON FUNCTION public.get_active_time_entry(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_active_time_entry(UUID) TO service_role;

DO $verify_time_block_and_active_entry$
DECLARE v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'time_blocks';
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'time_blocks must have no browser policies until a consumer exists';
  END IF;
  IF has_table_privilege('authenticated', 'public.time_blocks', 'SELECT')
     OR has_table_privilege('authenticated', 'public.time_blocks', 'INSERT')
     OR has_table_privilege('authenticated', 'public.time_blocks', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.time_blocks', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated retains unused time_blocks privileges';
  END IF;
  IF has_function_privilege('authenticated', 'public.get_active_time_entry(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.get_active_time_entry(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'parameterized get_active_time_entry remains browser-callable';
  END IF;
END
$verify_time_block_and_active_entry$;


-- A manager may decide another employee's sheet, never their own. The UI
-- excludes self-owned rows, but the database guard is the actual boundary.
CREATE OR REPLACE FUNCTION public.decide_timesheet(
  p_timesheet_id UUID,
  p_decision TEXT,
  p_approver_id UUID DEFAULT NULL,
  p_reason TEXT DEFAULT NULL
)
RETURNS TABLE(id UUID, status TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $decide$
DECLARE
  ts RECORD;
  v_staff RECORD;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Decision must be approved or rejected';
  END IF;

  SELECT s.id, s.business_id, s.role INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.is_active, s.active, true)
  LIMIT 1;
  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;
  IF p_approver_id IS NOT NULL AND p_approver_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT t.* INTO ts
  FROM public.timesheets t
  WHERE t.id = p_timesheet_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found' USING ERRCODE = 'P0002';
  END IF;
  IF ts.business_id IS DISTINCT FROM v_staff.business_id
     OR v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;
  IF ts.staff_id IS NOT DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Self-approval is not permitted' USING ERRCODE = '42501';
  END IF;
  IF ts.status <> 'submitted' THEN
    RAISE EXCEPTION 'Only submitted timesheets can be decided';
  END IF;

  UPDATE public.timesheets SET
    status = p_decision,
    approved_by = v_staff.id,
    approved_at = CASE WHEN p_decision = 'approved' THEN NOW() ELSE approved_at END,
    rejection_reason = p_reason
  WHERE timesheets.id = p_timesheet_id;

  IF ts.approval_id IS NOT NULL THEN
    UPDATE public.approvals SET status = p_decision, updated_at = NOW()
    WHERE approvals.id = ts.approval_id;
  END IF;

  IF p_decision = 'rejected' THEN
    UPDATE public.timesheets SET status = 'reopened' WHERE timesheets.id = p_timesheet_id;
  END IF;

  RETURN QUERY
    SELECT t.id, t.status FROM public.timesheets t WHERE t.id = p_timesheet_id;
END;
$decide$;

REVOKE ALL ON FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_timesheet(UUID, TEXT, UUID, TEXT) TO authenticated;


-- Sensitive HR records with no browser-facing consumer stay internal.
-- Earlier HR migrations granted staff_documents directly to authenticated
-- users; offboarding history was readable by every employee in a business.
-- The SECURITY DEFINER offboard_staff RPC remains the only supported browser
-- entry point and writes these records as its owner.
DO $drop_private_hr_policies$
DECLARE
  p record;
BEGIN
  FOR p IN
    SELECT tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('staff_documents', 'staff_offboarding_cases', 'staff_offboarding_items')
  LOOP
    EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, p.tablename);
  END LOOP;
END
$drop_private_hr_policies$;

ALTER TABLE public.staff_documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_offboarding_cases ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.staff_offboarding_items ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
  public.staff_documents,
  public.staff_offboarding_cases,
  public.staff_offboarding_items
FROM PUBLIC, anon, authenticated;

DO $verify_private_hr$
DECLARE
  v_table text;
  v_policy_count integer;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'staff_documents',
    'staff_offboarding_cases',
    'staff_offboarding_items'
  ]
  LOOP
    IF NOT (
      SELECT c.relrowsecurity
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relname = v_table
    ) THEN
      RAISE EXCEPTION 'RLS is not enabled on private HR table %', v_table;
    END IF;

    SELECT count(*) INTO v_policy_count
    FROM pg_policies
    WHERE schemaname = 'public' AND tablename = v_table;
    IF v_policy_count <> 0 THEN
      RAISE EXCEPTION 'private HR table % retains browser policies', v_table;
    END IF;

    IF has_table_privilege('authenticated', format('public.%I', v_table), 'SELECT')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'INSERT')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'UPDATE')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'DELETE')
       OR has_table_privilege('anon', format('public.%I', v_table), 'SELECT') THEN
      RAISE EXCEPTION 'browser role retains privileges on private HR table %', v_table;
    END IF;
  END LOOP;

  IF NOT has_function_privilege(
    'authenticated',
    'public.offboard_staff(uuid,uuid,text,timestamptz)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'authorized offboard_staff RPC was unintentionally disabled';
  END IF;
END
$verify_private_hr$;


-- Internal HR aggregates, history and role/payroll backing tables are consumed
-- through server-side workflows, not direct browser queries. Keep the service
-- role and SECURITY DEFINER RPC paths intact while removing PostgREST access.
DO $lock_internal_hr_tables$
DECLARE
  v_table text;
  p record;
  v_tables text[] := ARRAY[
    'attendance_settings',
    'attendance_summary',
    'leave_request_history',
    'staff_secondary_roles',
    'avenize_payroll_runs',
    'avenize_payroll_lines'
  ];
BEGIN
  FOREACH v_table IN ARRAY v_tables LOOP
    IF to_regclass(format('public.%I', v_table)) IS NULL THEN
      CONTINUE;
    END IF;

    FOR p IN
      SELECT policyname
      FROM pg_policies
      WHERE schemaname = 'public' AND tablename = v_table
    LOOP
      EXECUTE format('DROP POLICY %I ON public.%I', p.policyname, v_table);
    END LOOP;

    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', v_table);
    EXECUTE format(
      'REVOKE ALL ON TABLE public.%I FROM PUBLIC, anon, authenticated',
      v_table
    );

    IF has_table_privilege('authenticated', format('public.%I', v_table), 'SELECT')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'INSERT')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'UPDATE')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'DELETE')
       OR has_table_privilege('anon', format('public.%I', v_table), 'SELECT') THEN
      RAISE EXCEPTION 'browser privileges remain on internal HR table %', v_table;
    END IF;
  END LOOP;
END
$lock_internal_hr_tables$;


-- Pin search_path on legacy SECURITY DEFINER role-switching RPCs before
-- removing direct access to staff_secondary_roles.
ALTER FUNCTION public.get_staff_roles(uuid)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.set_active_role(uuid, text)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.clear_active_role(uuid)
  SET search_path = pg_catalog, public, pg_temp;


-- Attendance records are read directly by the employee attendance screen, but
-- all clock mutations are routed through server-verified SECURITY DEFINER RPCs.
-- Remove legacy self-update/admin FOR ALL policies so clients cannot forge
-- timestamps, location evidence, verification status or work-hour totals.
DO $attendance_record_policy_closure$
DECLARE
  p record;
BEGIN
  FOR p IN
    SELECT policyname
    FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'attendance_records'
  LOOP
    EXECUTE format('DROP POLICY %I ON public.attendance_records', p.policyname);
  END LOOP;
END
$attendance_record_policy_closure$;

ALTER TABLE public.attendance_records ENABLE ROW LEVEL SECURITY;
CREATE POLICY attendance_records_authorized_read
  ON public.attendance_records
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.staff me
      WHERE me.user_id = (SELECT auth.uid())
        AND (
          me.id = attendance_records.staff_id
          OR (
            me.business_id = attendance_records.business_id
            AND me.role IN ('owner', 'admin', 'manager', 'team_lead')
          )
        )
    )
  );

REVOKE ALL ON TABLE public.attendance_records FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.attendance_records TO authenticated;

DO $verify_attendance_record_boundary$
DECLARE
  v_policy_count integer;
BEGIN
  SELECT count(*) INTO v_policy_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'attendance_records'
    AND cmd = 'SELECT';
  IF v_policy_count <> 1 OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'attendance_records'
      AND cmd <> 'SELECT'
  ) THEN
    RAISE EXCEPTION 'attendance_records must have exactly one SELECT policy and no write policies';
  END IF;

  IF has_table_privilege('authenticated', 'public.attendance_records', 'INSERT')
     OR has_table_privilege('authenticated', 'public.attendance_records', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.attendance_records', 'DELETE')
     OR has_table_privilege('anon', 'public.attendance_records', 'SELECT') THEN
    RAISE EXCEPTION 'browser write or anonymous read privilege remains on attendance_records';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.clock_in_staff(numeric,numeric,numeric,text,text,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.clock_out_staff(numeric,numeric,numeric,text,text,uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.resolve_stale_attendance_session(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'attendance mutation RPCs must remain executable by authenticated users';
  END IF;
END
$verify_attendance_record_boundary$;


-- Correct the legacy clear_active_role owner/admin check: role alone is not
-- sufficient. An owner/admin may clear another persona only inside the same
-- business; cross-tenant staff IDs must never be accepted.
CREATE OR REPLACE FUNCTION public.clear_active_role(p_staff_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_caller public.staff%ROWTYPE;
  v_target public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_caller FROM public.get_current_staff();
  IF NOT FOUND THEN
    RETURN;
  END IF;

  SELECT * INTO v_target
  FROM public.staff
  WHERE id = p_staff_id;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  IF v_caller.id <> v_target.id
     AND NOT (
       v_caller.business_id = v_target.business_id
       AND v_caller.role IN ('owner', 'admin')
     ) THEN
    RETURN;
  END IF;

  UPDATE public.staff
  SET active_role = NULL
  WHERE id = v_target.id;
END;
$function$;

REVOKE ALL ON FUNCTION public.clear_active_role(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.clear_active_role(uuid) TO authenticated;

-- Normalize the remaining time-off and timesheet SECURITY DEFINER RPC
-- namespaces. These functions already enforce auth.uid() and tenant/role
-- checks; this prevents caller-controlled schemas from shadowing objects.
ALTER FUNCTION public.request_time_off(text, date, date, text)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.approve_time_off(uuid)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.deny_time_off(uuid, text)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.decide_timesheet(uuid, text, uuid, text)
  SET search_path = pg_catalog, public, pg_temp;

-- Pin the legacy production-contract SECURITY DEFINER entrypoints. Their
-- bodies are intentionally unchanged; this prevents caller-controlled
-- schemas from shadowing objects during privileged execution.
ALTER FUNCTION public.create_lead_request(uuid,text,text,text,uuid,numeric,text,numeric,text,jsonb)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.create_quote(uuid,text,jsonb,uuid,numeric,numeric,timestamptz,uuid)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.my_workspace_arrangement()
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.is_platform_admin()
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.builder_dashboard()
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.business_search(text,text[],integer)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.create_capture(text,text,text,uuid)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.finalize_recording(text,integer,bigint,uuid,uuid)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.generate_recording_signed_url(text,integer)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.increment_capture_view(uuid)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.send_meeting_chat_guest(uuid,text,text)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.send_meeting_chat(uuid,text)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.get_meeting_reports(uuid)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.generate_meeting_report(uuid,boolean)
  SET search_path = pg_catalog, public, pg_temp;
ALTER FUNCTION public.business_relationships(uuid,text,uuid,integer)
  SET search_path = pg_catalog, public, pg_temp;


-- Meeting recording finalization must authorize the registered media row, not
-- infer tenant ownership from a caller-controlled storage-path substring.
-- create_recording_upload_path stores paths under meetings/<meeting UUID>/...,
-- so the former business-UUID substring check rejected every normal upload.
CREATE OR REPLACE FUNCTION public.finalize_recording(
  p_storage_path TEXT,
  p_duration_seconds INTEGER DEFAULT NULL,
  p_size_bytes BIGINT DEFAULT NULL,
  p_meeting_id UUID DEFAULT NULL,
  p_capture_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $finalize_recording$
DECLARE
  v_staff RECORD;
  v_meeting_id UUID;
  v_capture_id UUID;
  v_has_media BOOLEAN := false;
  v_has_capture BOOLEAN := false;
  v_entity_id UUID;
BEGIN
  SELECT * INTO v_staff
  FROM public.get_current_staff()
  LIMIT 1;

  IF v_staff.business_id IS NULL
     OR p_storage_path IS NULL
     OR length(btrim(p_storage_path)) = 0 THEN
    RETURN false;
  END IF;

  SELECT mm.meeting_id INTO v_meeting_id
  FROM public.meeting_media mm
  JOIN public.meetings m ON m.id = mm.meeting_id
  WHERE mm.storage_path = p_storage_path
    AND m.business_id = v_staff.business_id
    AND (p_meeting_id IS NULL OR mm.meeting_id = p_meeting_id)
  LIMIT 1;
  v_has_media := FOUND;

  SELECT c.id, c.meeting_id
    INTO v_capture_id, v_entity_id
  FROM public.meeting_captures c
  WHERE c.storage_path = p_storage_path
    AND c.business_id = v_staff.business_id
    AND (p_capture_id IS NULL OR c.id = p_capture_id)
    AND (p_meeting_id IS NULL OR c.meeting_id = p_meeting_id)
  LIMIT 1;
  v_has_capture := FOUND;

  IF (p_meeting_id IS NOT NULL AND NOT v_has_media AND NOT v_has_capture)
     OR (p_capture_id IS NOT NULL AND NOT v_has_capture)
     OR (NOT v_has_media AND NOT v_has_capture) THEN
    RETURN false;
  END IF;

  UPDATE public.meeting_media mm
  SET processing_status = 'available',
      duration_seconds = CASE WHEN p_duration_seconds IS NULL THEN NULL ELSE GREATEST(p_duration_seconds, 0) END,
      size_bytes = CASE WHEN p_size_bytes IS NULL THEN NULL ELSE GREATEST(p_size_bytes, 0) END
  FROM public.meetings m
  WHERE mm.meeting_id = m.id
    AND mm.storage_path = p_storage_path
    AND m.business_id = v_staff.business_id
    AND (p_meeting_id IS NULL OR mm.meeting_id = p_meeting_id);

  UPDATE public.meeting_captures c
  SET processing_status = 'available',
      duration_seconds = CASE WHEN p_duration_seconds IS NULL THEN NULL ELSE GREATEST(p_duration_seconds, 0) END,
      size_bytes = CASE WHEN p_size_bytes IS NULL THEN NULL ELSE GREATEST(p_size_bytes, 0) END
  WHERE c.storage_path = p_storage_path
    AND c.business_id = v_staff.business_id
    AND (p_capture_id IS NULL OR c.id = p_capture_id)
    AND (p_meeting_id IS NULL OR c.meeting_id = p_meeting_id);

  v_entity_id := COALESCE(v_meeting_id, v_entity_id, v_capture_id);
  BEGIN
    PERFORM public.emit_business_event(
      v_staff.business_id,
      'recording_finalized',
      v_entity_id,
      jsonb_build_object('duration', p_duration_seconds, 'size', p_size_bytes)
    );
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RETURN true;
END;
$finalize_recording$;

-- create_capture is a tenant-scoped entry point. A caller may attach a capture
-- to a meeting only when that meeting belongs to the caller's active business.
CREATE OR REPLACE FUNCTION public.create_capture(
  p_title TEXT,
  p_capture_type TEXT DEFAULT 'screen',
  p_description TEXT DEFAULT NULL,
  p_meeting_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $create_capture$
DECLARE
  v_staff RECORD;
  v_capture_id UUID;
  v_path TEXT;
BEGIN
  SELECT * INTO v_staff
  FROM public.get_current_staff()
  LIMIT 1;

  IF v_staff.business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF p_meeting_id IS NOT NULL AND NOT EXISTS (
    SELECT 1
    FROM public.meetings m
    WHERE m.id = p_meeting_id
      AND m.business_id = v_staff.business_id
  ) THEN
    RAISE EXCEPTION 'Meeting not found or not authorized' USING ERRCODE = '42501';
  END IF;

  v_path := 'meetings/capture-' || extract(epoch from now())::bigint::TEXT
    || '-' || gen_random_uuid()::TEXT;

  INSERT INTO public.meeting_captures(
    business_id, title, description, capture_type, storage_path,
    processing_status, creator_id, meeting_id
  )
  VALUES (
    v_staff.business_id, p_title, p_description, p_capture_type, v_path,
    'pending', v_staff.id, p_meeting_id
  )
  RETURNING id INTO v_capture_id;

  RETURN jsonb_build_object('capture_id', v_capture_id, 'upload_path', v_path);
END;
$create_capture$;

REVOKE ALL ON FUNCTION public.create_capture(TEXT, TEXT, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_capture(TEXT, TEXT, TEXT, UUID) TO authenticated;
REVOKE ALL ON FUNCTION public.finalize_recording(TEXT, INTEGER, BIGINT, UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_recording(TEXT, INTEGER, BIGINT, UUID, UUID) TO authenticated;


-- Leave decisions must update request state and the employee's balance in one
-- transaction. The prior UI split these writes and passed the approver's staff
-- ID as the balance target, so the request could be approved without updating
-- the employee's balance. Resolve the approver in the target business and
-- reject self-approval before touching either row.
CREATE OR REPLACE FUNCTION public.approve_leave_request(
  p_request_id UUID,
  p_approved_by UUID,
  p_comments TEXT DEFAULT NULL
)
RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $approve_leave_request$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id UUID;
  v_actor_count INTEGER;
  v_balance_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT lr.business_id, lr.staff_id
    INTO v_target_business_id, v_request.staff_id
  FROM public.leave_requests lr
  WHERE lr.id = p_request_id;
  IF NOT FOUND OR v_request.staff_id IS NULL THEN
    RAISE EXCEPTION 'Leave request not found' USING ERRCODE = 'P0002';
  END IF;

  IF v_target_business_id IS NULL THEN
    SELECT s.business_id INTO v_target_business_id
    FROM public.staff s WHERE s.id = v_request.staff_id;
  END IF;
  IF v_target_business_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff target
    WHERE target.id = v_request.staff_id
      AND target.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Leave request tenant mismatch' USING ERRCODE = '42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;

  IF v_actor.role NOT IN ('owner', 'admin', 'manager')
     OR p_approved_by IS DISTINCT FROM v_actor.id
     OR v_request.staff_id = v_actor.id THEN
    RAISE EXCEPTION 'Not authorized to approve this leave request' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests lr
  WHERE lr.id = p_request_id
    AND COALESCE(lr.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;
  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending leave requests can be approved';
  END IF;

  UPDATE public.leave_requests
  SET status = 'approved',
      approved_by = v_actor.id,
      approved_at = now(),
      rejection_reason = p_comments,
      updated_at = now()
  WHERE id = p_request_id;

  UPDATE public.leave_balances
  SET used_days = used_days + v_request.total_days,
      pending_days = greatest(pending_days - v_request.total_days, 0),
      updated_at = now()
  WHERE staff_id = v_request.staff_id
    AND leave_type_id = v_request.leave_type_id
    AND year = EXTRACT(YEAR FROM v_request.start_date)::INTEGER;
  GET DIAGNOSTICS v_balance_count = ROW_COUNT;
  IF v_balance_count <> 1 THEN
    RAISE EXCEPTION 'Leave balance row is missing; approval rolled back';
  END IF;

  INSERT INTO public.leave_request_history(leave_request_id, action, actor_id, comment)
  VALUES (p_request_id, 'approved', v_actor.id, p_comments);

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$approve_leave_request$;

CREATE OR REPLACE FUNCTION public.reject_leave_request(
  p_request_id UUID,
  p_rejected_by UUID,
  p_reason TEXT
)
RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $reject_leave_request$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_actor public.staff%ROWTYPE;
  v_target_business_id UUID;
  v_actor_count INTEGER;
  v_balance_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_reason IS NULL OR length(btrim(p_reason)) = 0 THEN
    RAISE EXCEPTION 'A rejection reason is required';
  END IF;

  SELECT lr.business_id, lr.staff_id
    INTO v_target_business_id, v_request.staff_id
  FROM public.leave_requests lr
  WHERE lr.id = p_request_id;
  IF NOT FOUND OR v_request.staff_id IS NULL THEN
    RAISE EXCEPTION 'Leave request not found' USING ERRCODE = 'P0002';
  END IF;
  IF v_target_business_id IS NULL THEN
    SELECT s.business_id INTO v_target_business_id
    FROM public.staff s WHERE s.id = v_request.staff_id;
  END IF;
  IF v_target_business_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.staff target
    WHERE target.id = v_request.staff_id
      AND target.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Leave request tenant mismatch' USING ERRCODE = '42501';
  END IF;

  SELECT count(*) INTO v_actor_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_target_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  FOR UPDATE;
  IF v_actor.role NOT IN ('owner', 'admin', 'manager')
     OR p_rejected_by IS DISTINCT FROM v_actor.id
     OR v_request.staff_id = v_actor.id THEN
    RAISE EXCEPTION 'Not authorized to reject this leave request' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests lr
  WHERE lr.id = p_request_id
    AND COALESCE(lr.business_id, v_target_business_id) = v_target_business_id
  FOR UPDATE;
  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending leave requests can be rejected';
  END IF;

  UPDATE public.leave_requests
  SET status = 'rejected',
      approved_by = v_actor.id,
      approved_at = now(),
      rejection_reason = p_reason,
      updated_at = now()
  WHERE id = p_request_id;

  UPDATE public.leave_balances
  SET pending_days = greatest(pending_days - v_request.total_days, 0),
      updated_at = now()
  WHERE staff_id = v_request.staff_id
    AND leave_type_id = v_request.leave_type_id
    AND year = EXTRACT(YEAR FROM v_request.start_date)::INTEGER;
  GET DIAGNOSTICS v_balance_count = ROW_COUNT;
  IF v_balance_count <> 1 THEN
    RAISE EXCEPTION 'Leave balance row is missing; rejection rolled back';
  END IF;

  INSERT INTO public.leave_request_history(leave_request_id, action, actor_id, comment)
  VALUES (p_request_id, 'rejected', v_actor.id, p_reason);

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$reject_leave_request$;

REVOKE ALL ON FUNCTION public.approve_leave_request(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_leave_request(UUID, UUID, TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.reject_leave_request(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reject_leave_request(UUID, UUID, TEXT) TO authenticated;

-- The old parameterized balance mutator has no remaining browser consumer.
REVOKE ALL ON FUNCTION public.update_leave_balance(UUID, UUID, NUMERIC, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.update_leave_balance(UUID, UUID, NUMERIC, TEXT) TO service_role;
