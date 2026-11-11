-- Timesheets contain employee-specific working-hour and approval data. The
-- legacy business-wide SELECT/FOR ALL policies override claimant and approval
-- boundaries, so retain only self visibility and canonical approval visibility.

DROP POLICY IF EXISTS "timesheets_viewable_by_business" ON public.timesheets;
DROP POLICY IF EXISTS "timesheets_manageable_by_business" ON public.timesheets;
DROP POLICY IF EXISTS "timesheets_self_update" ON public.timesheets;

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
