-- A row-level policy cannot compare NEW values with OLD values in WITH CHECK.
-- Protect immutable staff identity/tenant attributes at the database boundary.
-- A member may update profile fields on their own staff row, but cannot change
-- the staff identity, tenant, role, or activation state to gain privileges.
CREATE OR REPLACE FUNCTION public.prevent_staff_self_membership_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO 'pg_catalog', 'public'
AS $function$
BEGIN
  IF auth.uid() IS NOT NULL
     AND OLD.user_id = auth.uid()
     AND (
       NEW.id IS DISTINCT FROM OLD.id
       OR NEW.business_id IS DISTINCT FROM OLD.business_id
       OR NEW.user_id IS DISTINCT FROM OLD.user_id
       OR NEW.role IS DISTINCT FROM OLD.role
       OR NEW.active IS DISTINCT FROM OLD.active
       OR NEW.is_active IS DISTINCT FROM OLD.is_active
     ) THEN
    RAISE EXCEPTION 'Members cannot change their own staff identity, tenant, role, or activation state'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS staff_prevent_self_membership_change ON public.staff;
CREATE TRIGGER staff_prevent_self_membership_change
BEFORE UPDATE ON public.staff
FOR EACH ROW
EXECUTE FUNCTION public.prevent_staff_self_membership_change();

DO $verify$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
    WHERE tgrelid = 'public.staff'::regclass
      AND tgname = 'staff_prevent_self_membership_change'
      AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'Staff self-membership immutability trigger was not installed';
  END IF;
END;
$verify$;
