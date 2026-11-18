-- Timesheets contain employee-specific working-hour and approval data. The
-- legacy business-wide SELECT/FOR ALL policies override claimant and approval
-- boundaries, so retain only self visibility and canonical approval visibility.

DROP POLICY IF EXISTS "timesheets_viewable_by_business" ON public.timesheets;
DROP POLICY IF EXISTS "timesheets_manageable_by_business" ON public.timesheets;
DROP POLICY IF EXISTS "timesheets_self_update" ON public.timesheets;
DROP POLICY IF EXISTS timesheets_select_self_or_manager ON public.timesheets;

-- Employees can always see their own draft/reopened/submitted/approved record.
-- Managers see another employee's record only through the canonical approval
-- visibility policy below, not through a blanket business-wide timesheet grant.
CREATE POLICY timesheets_select_self
  ON public.timesheets FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff claimant
      WHERE claimant.id = timesheets.staff_id
        AND claimant.user_id = auth.uid()
        AND COALESCE(claimant.active, TRUE) = TRUE
        AND COALESCE(claimant.is_active, TRUE) = TRUE
    )
  );

CREATE POLICY timesheets_select_visible_approval
  ON public.timesheets FOR SELECT
  USING (
    approval_id IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.current_visible_approval_ids() AS visible(approval_id)
      WHERE visible.approval_id = timesheets.approval_id
    )
  );

REVOKE INSERT, UPDATE, DELETE ON public.timesheets FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.timesheets TO authenticated;
