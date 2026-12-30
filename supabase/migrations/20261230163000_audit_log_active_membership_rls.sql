-- Audit-log reads must follow the canonical active-membership state.
-- A stale owner/admin role on a deactivated staff row must not preserve access.
DROP POLICY IF EXISTS "Admins can view audit logs" ON public.audit_logs;
DROP POLICY IF EXISTS "Active admins can view audit logs" ON public.audit_logs;

CREATE POLICY "Active admins can view audit logs"
ON public.audit_logs
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.business_id = audit_logs.business_id
      AND s.user_id = (select auth.uid())
      AND s.role IN ('owner', 'admin')
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
  )
);
