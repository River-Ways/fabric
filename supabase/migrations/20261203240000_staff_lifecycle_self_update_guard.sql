-- A member must not be able to restore their own access after offboarding.
-- staff_self_update intentionally permits profile edits on the user's own row,
-- including when inactive. Protect lifecycle fields without depending on the
-- order in which legacy migrations add optional offboarding columns.

CREATE OR REPLACE FUNCTION public.prevent_staff_self_lifecycle_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_actor_id uuid;
  v_new jsonb := to_jsonb(NEW);
  v_old jsonb := to_jsonb(OLD);
BEGIN
  -- Direct database administration and trusted service_role workflows remain
  -- available. Browser roles must have an active management membership.
  IF auth.role() IS NULL OR auth.role() = 'service_role'
     OR current_user IN ('postgres', 'supabase_admin') THEN
    RETURN NEW;
  END IF;

  -- JSON row comparison also covers deactivated_at/deactivated_by/reason when
  -- those columns are added by later legacy-closure migrations.
  IF v_new->'active' IS NOT DISTINCT FROM v_old->'active'
     AND v_new->'is_active' IS NOT DISTINCT FROM v_old->'is_active'
     AND v_new->'deactivated_at' IS NOT DISTINCT FROM v_old->'deactivated_at'
     AND v_new->'deactivated_by' IS NOT DISTINCT FROM v_old->'deactivated_by'
     AND v_new->'deactivation_reason' IS NOT DISTINCT FROM v_old->'deactivation_reason' THEN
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
  BEFORE UPDATE ON public.staff
  FOR EACH ROW
  EXECUTE FUNCTION public.prevent_staff_self_lifecycle_update();

COMMENT ON FUNCTION public.prevent_staff_self_lifecycle_update() IS
  'Prevents a staff member from self-deactivating or self-reactivating through the permissive profile self-update policy; lifecycle changes require another active business manager.';
