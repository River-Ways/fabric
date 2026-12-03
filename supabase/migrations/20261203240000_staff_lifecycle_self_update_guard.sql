-- A member must not be able to restore their own access after offboarding.
-- staff_self_update intentionally permits profile edits on the user's own row,
-- including when inactive. Protect lifecycle flags with a separate trigger so
-- only another active owner/admin/manager in the same business can change them.

CREATE OR REPLACE FUNCTION public.prevent_staff_self_lifecycle_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_actor_id uuid;
BEGIN
  -- Direct database administration and trusted service_role workflows remain
  -- available. Browser roles must have an active management membership.
  IF auth.role() IS NULL OR auth.role() = 'service_role' THEN
    RETURN NEW;
  END IF;

  SELECT actor.id
    INTO v_actor_id
    FROM public.get_current_staff() AS actor
    WHERE actor.business_id = OLD.business_id
      AND actor.role IN ('owner', 'admin', 'manager')
    LIMIT 1;

  IF v_actor_id IS NULL OR v_actor_id = OLD.id THEN
    RAISE EXCEPTION 'Only another active owner, admin, or manager in this business may change staff access status.'
      USING ERRCODE = '42501';
  END IF;

  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS staff_lifecycle_authority ON public.staff;
CREATE TRIGGER staff_lifecycle_authority
  BEFORE UPDATE OF active, is_active, deactivated_at, deactivated_by, deactivation_reason
  ON public.staff
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_staff_self_lifecycle_update();

COMMENT ON FUNCTION public.prevent_staff_self_lifecycle_update() IS
  'Prevents a staff member from self-deactivating or self-reactivating through the permissive profile self-update policy; lifecycle changes require another active business manager.';
