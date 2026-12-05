-- Freeze the tenant and auth identity of a staff membership.
-- Profile fields remain editable under staff_self_update; changing the
-- membership's business or auth user must use the canonical invite flow.
CREATE OR REPLACE FUNCTION public.prevent_staff_identity_transfer()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public', 'pg_temp'
AS $function$
BEGIN
  IF NEW.id IS DISTINCT FROM OLD.id
     OR NEW.business_id IS DISTINCT FROM OLD.business_id
     OR NEW.user_id IS DISTINCT FROM OLD.user_id THEN
    RAISE EXCEPTION
      'Staff identity and business scope are immutable; use the approved membership flow.'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS staff_identity_immutability ON public.staff;

CREATE TRIGGER staff_identity_immutability
BEFORE UPDATE OF id, business_id, user_id
ON public.staff
FOR EACH ROW
EXECUTE FUNCTION public.prevent_staff_identity_transfer();

COMMENT ON FUNCTION public.prevent_staff_identity_transfer()
IS 'Prevents direct changes to a staff membership primary identity, auth user binding, or tenant binding. Membership changes must use canonical invite/acceptance flows.';
