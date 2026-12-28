-- Forward-only closure for the live staff tenant-identity escalation.
--
-- The historical role immutability trigger only protects role/member_kind.
-- The permissive staff_self_update policy can still match an employee's own
-- row while business_id is changed. A business membership is an authorization
-- boundary: client JWTs must never move a staff identity between tenants.
-- River Ways' trusted service-role workflows may perform controlled transfers.
CREATE OR REPLACE FUNCTION public.enforce_staff_role_immutability()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $function$
BEGIN
  IF NEW.business_id IS DISTINCT FROM OLD.business_id
     AND auth.jwt()->>'role' IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'Staff business membership cannot be changed by a client session.'
      USING ERRCODE = '42501';
  END IF;

  IF (NEW.role IS DISTINCT FROM OLD.role
      OR NEW.member_kind IS DISTINCT FROM OLD.member_kind)
     AND auth.jwt()->>'role' IS DISTINCT FROM 'service_role' THEN
    PERFORM 1
      FROM public.get_current_staff() AS actor
     WHERE actor.business_id = OLD.business_id
       AND actor.role IN ('owner', 'admin');

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Only owners/admins may change staff role or member kind.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS staff_role_immutability ON public.staff;
CREATE TRIGGER staff_role_immutability
  BEFORE UPDATE ON public.staff
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_staff_role_immutability();

COMMENT ON FUNCTION public.enforce_staff_role_immutability() IS
  'Protects staff authorization identity: client sessions cannot change business_id; role/member_kind changes require an owner/admin in the original business. Trusted service_role workflows may perform controlled changes.';

DO $verify$
DECLARE
  v_definition text;
BEGIN
  IF NOT EXISTS (
    SELECT 1
      FROM pg_trigger
     WHERE tgrelid = 'public.staff'::regclass
       AND tgname = 'staff_role_immutability'
       AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'staff_role_immutability trigger is missing';
  END IF;

  SELECT pg_get_functiondef('public.enforce_staff_role_immutability()'::regprocedure)
    INTO v_definition;

  IF position('NEW.business_id' IN v_definition) = 0
     OR position('auth.jwt()' IN v_definition) = 0
     OR position('get_current_staff' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Staff identity guard does not contain all required authorization checks';
  END IF;
END;
$verify$;
