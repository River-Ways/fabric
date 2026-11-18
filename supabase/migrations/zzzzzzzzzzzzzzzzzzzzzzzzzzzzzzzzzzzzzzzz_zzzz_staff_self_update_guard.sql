-- Close self-service privilege escalation through staff_self_update.
-- The prior role trigger allowed an admin to promote their own row, and the
-- self-update RLS policy did not stop a member from changing business_id or
-- reactivating their own membership.

BEGIN;

CREATE OR REPLACE FUNCTION public.enforce_staff_role_immutability()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_actor_id uuid;
  v_actor_role text;
  v_actor_count integer;
BEGIN
  IF NEW.role IS DISTINCT FROM OLD.role
     OR NEW.member_kind IS DISTINCT FROM OLD.member_kind THEN
    SELECT count(*) INTO v_actor_count
    FROM public.get_current_staff() gcs
    WHERE gcs.business_id = OLD.business_id;

    IF v_actor_count <> 1 THEN
      RAISE EXCEPTION 'A single active actor membership is required to change staff authority.'
        USING errcode = '42501';
    END IF;

    SELECT gcs.id, gcs.role
      INTO v_actor_id, v_actor_role
    FROM public.get_current_staff() gcs
    WHERE gcs.business_id = OLD.business_id
    LIMIT 1;

    IF v_actor_id = OLD.id THEN
      RAISE EXCEPTION 'Users cannot change their own role or member kind.'
        USING errcode = '42501';
    END IF;

    IF v_actor_role = 'owner' THEN
      RETURN NEW;
    END IF;

    -- Admins may manage ordinary staff, but cannot create, edit or demote
    -- owner/admin accounts. Only an owner may change those authority levels.
    IF v_actor_role = 'admin'
       AND OLD.role NOT IN ('owner', 'admin')
       AND NEW.role NOT IN ('owner', 'admin') THEN
      RETURN NEW;
    END IF;

    RAISE EXCEPTION 'Only an owner may change owner/admin authority; admins may manage ordinary staff.'
      USING errcode = '42501';
  END IF;

  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_staff_self_update_boundary()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_forbidden_fields text[];
BEGIN
  IF auth.uid() IS NOT NULL AND OLD.user_id = auth.uid() THEN
    SELECT array_agg(protected.field_name)
      INTO v_forbidden_fields
    FROM unnest(ARRAY[
      'business_id',
      'user_id',
      'role',
      'member_kind',
      'active',
      'is_active',
      'deactivated_at',
      'deactivated_by',
      'deactivation_reason',
      'email',
      'department',
      'department_id',
      'job_title',
      'manager_id',
      'head_id',
      'team_id',
      'functional_role_id',
      'active_role',
      'is_beta_tester',
      'onboarding_completed',
      'sso_connection_id',
      'created_at',
      'updated_at',
      'employment_status',
      'employment_type'
    ]) AS protected(field_name)
    WHERE (to_jsonb(NEW) -> protected.field_name)
       IS DISTINCT FROM (to_jsonb(OLD) -> protected.field_name);

    IF v_forbidden_fields IS NOT NULL THEN
      RAISE EXCEPTION 'Self-service profile updates cannot change protected staff fields: %',
        array_to_string(v_forbidden_fields, ', ')
        USING errcode = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.enforce_staff_role_immutability() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.enforce_staff_self_update_boundary() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS staff_self_update_boundary ON public.staff;
CREATE TRIGGER staff_self_update_boundary
  BEFORE UPDATE ON public.staff
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_staff_self_update_boundary();

COMMENT ON FUNCTION public.enforce_staff_role_immutability() IS
  'Role/member_kind changes require a distinct owner/admin actor; admins cannot promote themselves or create owner/admin accounts.';
COMMENT ON FUNCTION public.enforce_staff_self_update_boundary() IS
  'Self-service staff updates may edit profile fields but cannot move business membership, reactivate access, or change employment/authority fields.';

COMMIT;
