-- Security boundary: audit records are visible only to business owners and admins.
-- Client applications write through public.record_audit(), which verifies auth.uid()
-- and the caller's business membership. Direct table DML is not an approved write path.

BEGIN;

DROP POLICY IF EXISTS "Admins can view audit logs" ON public.audit_logs;
DROP POLICY IF EXISTS "Audit logs same business" ON public.audit_logs;
DROP POLICY IF EXISTS "Audit view" ON public.audit_logs;
DROP POLICY IF EXISTS "audit_logs_select_same_business" ON public.audit_logs;
DROP POLICY IF EXISTS "audit_logs_owner_admin_read" ON public.audit_logs;
DROP POLICY IF EXISTS "Audit insert" ON public.audit_logs;

CREATE POLICY "audit_logs_owner_admin_read"
  ON public.audit_logs
  FOR SELECT
  TO authenticated
  USING (
    business_id IN (
      SELECT s.business_id
      FROM public.get_current_staff() AS s
      WHERE s.role IN ('owner', 'admin')
    )
  );

-- Preserve the SECURITY DEFINER record_audit() path. Do not allow clients to
-- insert forged events or rewrite/delete historical audit records directly.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE
  ON TABLE public.audit_logs
  FROM anon, authenticated;

COMMENT ON POLICY "audit_logs_owner_admin_read" ON public.audit_logs
  IS 'Only current business owners and admins returned by get_current_staff() can read business audit history.';

COMMIT;
