-- Staff identity and tenant scope are immutable after membership creation.
--
-- The staff_self_update RLS policy intentionally allows users to edit their
-- own profile fields. RLS evaluates user_id = auth.uid(), but without this
-- trigger that policy also permits changing business_id or user_id while
-- keeping the same user_id predicate true. Table-level UPDATE grants make
-- those identity columns writable unless the row itself enforces immutability.
--
-- Membership changes must go through canonical invite/acceptance flows, which
-- create a new staff membership with server-derived tenant scope.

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
IS 'Prevents changing staff primary identity, user binding, or tenant binding through direct row updates; membership changes must use canonical invite/acceptance flows.';
