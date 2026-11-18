-- Business profile edits are administrative. Migration 074's policy
-- checked membership but did not enforce the owner/admin role stated in its
-- comment, allowing any authenticated business member to update the row.

BEGIN;

DROP POLICY IF EXISTS "businesses_own_update" ON public.businesses;

CREATE POLICY "businesses_own_update"
  ON public.businesses
  FOR UPDATE
  TO authenticated
  USING (
    id IN (
      SELECT current_staff.business_id
      FROM public.get_current_staff() AS current_staff
      WHERE current_staff.role IN ('owner', 'admin')
    )
  )
  WITH CHECK (
    id IN (
      SELECT current_staff.business_id
      FROM public.get_current_staff() AS current_staff
      WHERE current_staff.role IN ('owner', 'admin')
    )
  );

COMMIT;
