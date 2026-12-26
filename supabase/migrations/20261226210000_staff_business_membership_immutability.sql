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

-- Fail the migration if the protection function is not attached to staff.
-- A correct function body without its trigger would provide no protection.
DO $verify$
DECLARE
  v_trigger_count integer;
  v_definition text;
BEGIN
  SELECT count(*)
    INTO v_trigger_count
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relname = 'staff'
     AND t.tgname = 'staff_role_immutability'
     AND NOT t.tgisinternal
     AND (t.tgtype & 2) = 2
     AND (t.tgtype & 16) = 16;

  IF v_trigger_count <> 1 THEN
    RAISE EXCEPTION
      'staff membership immutability trigger missing or not BEFORE UPDATE (%)',
      v_trigger_count;
  END IF;

  SELECT pg_get_functiondef(p.oid)
    INTO v_definition
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname = 'enforce_staff_role_immutability'
     AND pg_get_function_identity_arguments(p.oid) = '';

  IF v_definition IS NULL
     OR v_definition NOT ILIKE '%NEW.business_id IS DISTINCT FROM OLD.business_id%' THEN
    RAISE EXCEPTION
      'staff membership immutability function does not enforce business_id immutability';
  END IF;
END
$verify$;
