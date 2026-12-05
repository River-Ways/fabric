-- Prevent a staff member from self-assigning owner/admin/manager secondary roles.
-- The self-service ALL policy allowed any authenticated staff member to insert
-- a row with role='owner' or role='admin'. Keep role assignment owner/admin-only.

DROP POLICY IF EXISTS staff_secondary_roles_self ON public.staff_secondary_roles;

DO $secondary_role_policy$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public'
      AND tablename='staff_secondary_roles'
      AND policyname='staff_secondary_roles_business_admin'
  ) THEN
    EXECUTE 'ALTER POLICY staff_secondary_roles_business_admin ON public.staff_secondary_roles TO authenticated';
  END IF;
END;
$secondary_role_policy$;

DO $secondary_role_assertion$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public'
      AND tablename='staff_secondary_roles'
      AND policyname='staff_secondary_roles_self'
  ) THEN
    RAISE EXCEPTION 'staff members must not self-assign secondary roles';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public'
      AND tablename='staff_secondary_roles'
      AND policyname='staff_secondary_roles_business_admin'
      AND roles = ARRAY['authenticated']::name[]
  ) THEN
    RAISE EXCEPTION 'secondary-role assignment must remain authenticated owner/admin-only';
  END IF;
END;
$secondary_role_assertion$;
