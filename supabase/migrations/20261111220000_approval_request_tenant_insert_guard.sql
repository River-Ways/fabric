-- The legacy INSERT policy allowed a requester_id belonging to the caller
-- without proving that the staff row belonged to the approval's business.
-- Keep request creation tenant-bound and require active membership.

DROP POLICY IF EXISTS "Staff can create approvals" ON public.approvals;
CREATE POLICY approvals_insert_requester_or_admin_same_business
  ON public.approvals FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.staff requester
      WHERE requester.id = approvals.requester_id
        AND requester.user_id = auth.uid()
        AND requester.business_id = approvals.business_id
        AND COALESCE(requester.active, TRUE) = TRUE
        AND COALESCE(requester.is_active, TRUE) = TRUE
    )
    OR EXISTS (
      SELECT 1 FROM public.staff admin
      WHERE admin.user_id = auth.uid()
        AND admin.business_id = approvals.business_id
        AND admin.role IN ('owner', 'admin')
        AND COALESCE(admin.active, TRUE) = TRUE
        AND COALESCE(admin.is_active, TRUE) = TRUE
    )
  );
