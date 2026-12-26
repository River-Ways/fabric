-- Prevent direct cross-tenant membership reassignment through staff_self_update.
-- The existing RLS policy permits a user to UPDATE their own staff row and
-- checks only user_id = auth.uid(). The earlier immutability trigger protects
-- role/member_kind but did not protect business_id. A caller could therefore
-- move their own membership to another business and inherit its tenant scope.
--
-- Business transfers must be implemented as an explicit, separately
-- authorized workflow; direct row mutation is never a transfer mechanism.
CREATE OR REPLACE FUNCTION public.enforce_staff_role_immutability()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.business_id IS DISTINCT FROM OLD.business_id THEN
    RAISE EXCEPTION
      'Staff business membership cannot be changed directly; use an authorized membership transfer workflow.'
      USING ERRCODE = '42501';
  END IF;

  IF NEW.role IS DISTINCT FROM OLD.role
     OR NEW.member_kind IS DISTINCT FROM OLD.member_kind THEN
    PERFORM 1
      FROM public.get_current_staff() gcs
      WHERE gcs.business_id = OLD.business_id
        AND gcs.role IN ('owner', 'admin');
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Only owners/admins may change staff role or member kind.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.enforce_staff_role_immutability() IS
  'Prevents self-promotion and direct cross-tenant staff reassignment. Role/member_kind changes require owner/admin; business_id is immutable outside a dedicated transfer workflow.';
