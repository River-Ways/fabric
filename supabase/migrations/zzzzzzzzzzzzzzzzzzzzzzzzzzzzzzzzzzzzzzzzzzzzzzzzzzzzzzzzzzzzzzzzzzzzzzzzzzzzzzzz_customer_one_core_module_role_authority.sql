-- Restore the intended role boundaries on Customer One's core CRM,
-- Projects, Tasks and Branding surfaces. Several legacy ALL policies were
-- broader than the accompanying role-specific policies and made those
-- restrictions ineffective because permissive RLS policies are OR-combined.

-- Clients: preserve same-business CRUD policies, but let only managers/admins
-- delete through clients_delete_manager.
DROP POLICY IF EXISTS clients_business_modify ON public.clients;

-- Projects: preserve specific same-business SELECT/INSERT/UPDATE policies and
-- the manager-only DELETE policy.
DROP POLICY IF EXISTS "Projects same business" ON public.projects;

-- Tasks: the dedicated authenticated CRUD policies already cover this table;
-- remove the duplicate PUBLIC ALL policy.
DROP POLICY IF EXISTS "Tasks same business" ON public.tasks;

-- Branding: all business members may view assets; only owners/managers may
-- create, change or delete them.
DROP POLICY IF EXISTS "Brand assets same business" ON public.brand_assets;
ALTER POLICY "Brand assets manage" ON public.brand_assets TO authenticated;
ALTER POLICY "Brand assets view" ON public.brand_assets TO authenticated;

-- Feature overrides already have equivalent authenticated-scoped policies.
-- Remove the duplicate PUBLIC policies so the authenticated policies are the
-- only browser-facing authority.
DROP POLICY IF EXISTS "Business overrides admin only" ON public.business_feature_overrides;
DROP POLICY IF EXISTS "Business overrides same business" ON public.business_feature_overrides;

DO $core_role_policy_assertion$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public'
      AND (
        (tablename='clients' AND policyname='clients_business_modify')
        OR (tablename='projects' AND policyname='Projects same business')
        OR (tablename='tasks' AND policyname='Tasks same business')
        OR (tablename='brand_assets' AND policyname='Brand assets same business')
        OR (tablename='business_feature_overrides' AND policyname IN ('Business overrides admin only','Business overrides same business'))
      )
  ) THEN
    RAISE EXCEPTION 'legacy broad core-module policies remain';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='clients' AND policyname='clients_delete_manager')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='projects' AND policyname='projects_delete_manager')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='brand_assets' AND policyname='Brand assets manage' AND roles=ARRAY['authenticated']::name[])
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='brand_assets' AND policyname='Brand assets view' AND roles=ARRAY['authenticated']::name[]) THEN
    RAISE EXCEPTION 'core-module role-specific policies are missing or mis-scoped';
  END IF;
END;
$core_role_policy_assertion$;
