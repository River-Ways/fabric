-- Restore least-privilege role boundaries on Customer One core CRM,
-- Projects, Tasks, Branding and feature-override surfaces.
--
-- PostgreSQL permissive policies are OR-combined. Removing a broad FOR ALL
-- policy is necessary, but every legitimate command must be re-established
-- explicitly. The role sets below mirror src/lib/permissions.ts.

-- Clients: everyone in the business may read; owner/admin/manager may create
-- and edit; only owner/admin may delete (manager has no CRM delete permission).
DROP POLICY IF EXISTS clients_business_modify ON public.clients;
DROP POLICY IF EXISTS clients_business_insert ON public.clients;
DROP POLICY IF EXISTS clients_business_update ON public.clients;
DROP POLICY IF EXISTS clients_delete_manager ON public.clients;
DROP POLICY IF EXISTS clients_delete_owner_admin ON public.clients;

CREATE POLICY clients_business_insert
  ON public.clients FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = clients.business_id
      AND cs.role IN ('owner', 'admin', 'manager')
  ));

CREATE POLICY clients_business_update
  ON public.clients FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = clients.business_id
      AND cs.role IN ('owner', 'admin', 'manager')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = clients.business_id
      AND cs.role IN ('owner', 'admin', 'manager')
  ));

CREATE POLICY clients_delete_owner_admin
  ON public.clients FOR DELETE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = clients.business_id
      AND cs.role IN ('owner', 'admin')
  ));

-- Projects: all members may read; owner/admin/manager/team_lead may create and
-- edit; only owner/admin/manager may delete.
DROP POLICY IF EXISTS "Projects same business" ON public.projects;
DROP POLICY IF EXISTS projects_business_select ON public.projects;
DROP POLICY IF EXISTS projects_business_insert ON public.projects;
DROP POLICY IF EXISTS projects_business_update ON public.projects;
DROP POLICY IF EXISTS projects_delete_manager ON public.projects;

CREATE POLICY projects_business_select
  ON public.projects FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = projects.business_id
  ));

CREATE POLICY projects_business_insert
  ON public.projects FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = projects.business_id
      AND cs.role IN ('owner', 'admin', 'manager', 'team_lead')
  ));

CREATE POLICY projects_business_update
  ON public.projects FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = projects.business_id
      AND cs.role IN ('owner', 'admin', 'manager', 'team_lead')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = projects.business_id
      AND cs.role IN ('owner', 'admin', 'manager', 'team_lead')
  ));

CREATE POLICY projects_delete_manager
  ON public.projects FOR DELETE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = projects.business_id
      AND cs.role IN ('owner', 'admin', 'manager')
  ));

-- Tasks: all members may read/create/edit; owner/admin/manager/team_lead may
-- delete. Staff cannot delete tasks.
DROP POLICY IF EXISTS "Tasks same business" ON public.tasks;
DROP POLICY IF EXISTS tasks_business_select ON public.tasks;
DROP POLICY IF EXISTS tasks_business_insert ON public.tasks;
DROP POLICY IF EXISTS tasks_business_update ON public.tasks;
DROP POLICY IF EXISTS tasks_delete_manager ON public.tasks;

CREATE POLICY tasks_business_select
  ON public.tasks FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = tasks.business_id
  ));

CREATE POLICY tasks_business_insert
  ON public.tasks FOR INSERT TO authenticated
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = tasks.business_id
      AND cs.role IN ('owner', 'admin', 'manager', 'team_lead', 'staff')
  ));

CREATE POLICY tasks_business_update
  ON public.tasks FOR UPDATE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = tasks.business_id
      AND cs.role IN ('owner', 'admin', 'manager', 'team_lead', 'staff')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = tasks.business_id
      AND cs.role IN ('owner', 'admin', 'manager', 'team_lead', 'staff')
  ));

CREATE POLICY tasks_delete_manager
  ON public.tasks FOR DELETE TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = tasks.business_id
      AND cs.role IN ('owner', 'admin', 'manager', 'team_lead')
  ));

-- Branding: all business members may view; existing owner/manager manage
-- boundary is retained, now explicitly scoped to authenticated sessions.
DROP POLICY IF EXISTS "Brand assets same business" ON public.brand_assets;
ALTER POLICY "Brand assets manage" ON public.brand_assets TO authenticated;
ALTER POLICY "Brand assets view" ON public.brand_assets TO authenticated;

-- Feature overrides are visible to same-business members and writable only by
-- owners/admins. The previous broad PUBLIC policies are removed and recreated
-- as authenticated-only policies with explicit same-business predicates.
DROP POLICY IF EXISTS "Business overrides admin only" ON public.business_feature_overrides;
DROP POLICY IF EXISTS "Business overrides same business" ON public.business_feature_overrides;

CREATE POLICY "Business overrides same business"
  ON public.business_feature_overrides FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = business_feature_overrides.business_id
  ));

CREATE POLICY "Business overrides admin only"
  ON public.business_feature_overrides FOR ALL TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = business_feature_overrides.business_id
      AND cs.role IN ('owner', 'admin')
  ))
  WITH CHECK (EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = business_feature_overrides.business_id
      AND cs.role IN ('owner', 'admin')
  ));

DO $core_role_policy_assertion$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND (
        (tablename = 'clients' AND policyname = 'clients_business_modify')
        OR (tablename = 'projects' AND policyname = 'Projects same business')
        OR (tablename = 'tasks' AND policyname = 'Tasks same business')
        OR (tablename = 'brand_assets' AND policyname = 'Brand assets same business')
      )
  ) THEN
    RAISE EXCEPTION 'legacy broad core-module policies remain';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='clients' AND policyname='clients_business_insert' AND cmd='INSERT' AND roles=ARRAY['authenticated']::name[])
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='clients' AND policyname='clients_business_update' AND cmd='UPDATE' AND roles=ARRAY['authenticated']::name[])
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='clients' AND policyname='clients_delete_owner_admin' AND cmd='DELETE' AND roles=ARRAY['authenticated']::name[])
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='projects' AND policyname='projects_delete_manager' AND cmd='DELETE' AND roles=ARRAY['authenticated']::name[])
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='tasks' AND policyname='tasks_delete_manager' AND cmd='DELETE' AND roles=ARRAY['authenticated']::name[])
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='brand_assets' AND policyname='Brand assets manage' AND roles=ARRAY['authenticated']::name[])
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='brand_assets' AND policyname='Brand assets view' AND roles=ARRAY['authenticated']::name[])
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='business_feature_overrides' AND policyname='Business overrides admin only' AND cmd='ALL' AND roles=ARRAY['authenticated']::name[])
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='business_feature_overrides' AND policyname='Business overrides same business' AND cmd='SELECT' AND roles=ARRAY['authenticated']::name[]) THEN
    RAISE EXCEPTION 'core-module role-specific policies are missing or mis-scoped';
  END IF;
END;
$core_role_policy_assertion$;
