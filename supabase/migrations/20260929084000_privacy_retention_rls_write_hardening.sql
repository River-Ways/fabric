-- Harden write paths for the retention/legal-hold control plane.
DROP POLICY IF EXISTS organization_legal_holds_insert_admin ON public.organization_legal_holds;
CREATE POLICY organization_legal_holds_insert_admin ON public.organization_legal_holds FOR INSERT TO authenticated
WITH CHECK (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=organization_legal_holds.organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin')));

DROP POLICY IF EXISTS organization_legal_holds_update_admin ON public.organization_legal_holds;
CREATE POLICY organization_legal_holds_update_admin ON public.organization_legal_holds FOR UPDATE TO authenticated
USING (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=organization_legal_holds.organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin')))
WITH CHECK (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=organization_legal_holds.organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin')));

DROP POLICY IF EXISTS privacy_processing_runs_insert_admin ON public.privacy_processing_runs;
CREATE POLICY privacy_processing_runs_insert_admin ON public.privacy_processing_runs FOR INSERT TO authenticated
WITH CHECK (EXISTS (SELECT 1 FROM public.organization_memberships om WHERE om.organization_id=privacy_processing_runs.organization_id AND om.user_id=(select auth.uid()) AND om.is_active AND om.role IN ('group_owner','group_admin') AND privacy_processing_runs.initiated_by=(select auth.uid())));

DROP TRIGGER IF EXISTS organization_data_retention_policies_updated_at ON public.organization_data_retention_policies;
CREATE TRIGGER organization_data_retention_policies_updated_at
BEFORE UPDATE ON public.organization_data_retention_policies
FOR EACH ROW EXECUTE FUNCTION public.update_updated_at();