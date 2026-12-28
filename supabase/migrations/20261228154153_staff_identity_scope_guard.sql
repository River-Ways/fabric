BEGIN;
DROP TRIGGER IF EXISTS staff_role_immutability ON public.staff;
DROP FUNCTION IF EXISTS public.enforce_staff_role_immutability();

CREATE OR REPLACE FUNCTION public.guard_staff_identity_scope()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_actor_role text;
  v_actor_business_id uuid;
BEGIN
  IF (
       auth.uid() IS NULL
       AND current_user IN ('postgres', 'supabase_admin')
     )
     OR current_user = 'service_role'
     OR auth.role() = 'service_role' THEN
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
  END IF;

  SELECT actor.role, actor.business_id
    INTO v_actor_role, v_actor_business_id
  FROM public.get_current_staff() AS actor
  LIMIT 1;

  IF v_actor_role IS NULL OR v_actor_business_id IS NULL THEN
    RAISE EXCEPTION 'A verified business staff identity is required for staff mutations'
      USING ERRCODE = '42501';
  END IF;

  IF TG_OP = 'INSERT' THEN
    IF NEW.business_id IS DISTINCT FROM v_actor_business_id THEN
      RAISE EXCEPTION 'Staff cannot be created outside the actor business' USING ERRCODE = '42501';
    END IF;
    IF v_actor_role = 'manager' THEN
      IF NEW.role IN ('owner', 'admin')
         OR NEW.member_kind IN ('owner', 'admin')
         OR NEW.active_role IN ('owner', 'admin') THEN
        RAISE EXCEPTION 'Managers cannot create owner or admin staff' USING ERRCODE = '42501';
      END IF;
    ELSIF v_actor_role NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION 'Only business owners, admins, or managers can create staff' USING ERRCODE = '42501';
    END IF;
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' THEN
    IF OLD.business_id IS DISTINCT FROM v_actor_business_id
       OR NEW.business_id IS DISTINCT FROM OLD.business_id THEN
      RAISE EXCEPTION 'Staff cannot change tenant association or update staff outside their business'
        USING ERRCODE = '42501';
    END IF;

    IF v_actor_role IN ('owner', 'admin') THEN
      RETURN NEW;
    ELSIF v_actor_role = 'manager' THEN
      IF (to_jsonb(NEW) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'department', 'job_title',
            'bio', 'hobbies', 'location', 'pronouns', 'emergency_contact',
            'updated_at'
          ]::text[])
         IS DISTINCT FROM
         (to_jsonb(OLD) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'department', 'job_title',
            'bio', 'hobbies', 'location', 'pronouns', 'emergency_contact',
            'updated_at'
          ]::text[]) THEN
        RAISE EXCEPTION 'Managers cannot change staff identity, role, membership, or activation state'
          USING ERRCODE = '42501';
      END IF;
      RETURN NEW;
    ELSE
      IF OLD.user_id IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Staff may update only their own profile' USING ERRCODE = '42501';
      END IF;
      IF (to_jsonb(NEW) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'bio', 'hobbies',
            'location', 'pronouns', 'emergency_contact', 'updated_at'
          ]::text[])
         IS DISTINCT FROM
         (to_jsonb(OLD) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'bio', 'hobbies',
            'location', 'pronouns', 'emergency_contact', 'updated_at'
          ]::text[]) THEN
        RAISE EXCEPTION 'Staff may update profile fields only; role and tenant identity are protected'
          USING ERRCODE = '42501';
      END IF;
      RETURN NEW;
    END IF;
  ELSIF TG_OP = 'DELETE' THEN
    IF OLD.business_id IS DISTINCT FROM v_actor_business_id THEN
      RAISE EXCEPTION 'Staff cannot be deleted outside the actor business' USING ERRCODE = '42501';
    END IF;
    IF v_actor_role IN ('owner', 'admin') THEN RETURN OLD; END IF;
    IF v_actor_role = 'manager'
       AND OLD.role NOT IN ('owner', 'admin')
       AND OLD.member_kind NOT IN ('owner', 'admin') THEN
      RETURN OLD;
    END IF;
    RAISE EXCEPTION 'This role cannot delete the selected staff record' USING ERRCODE = '42501';
  END IF;
  RETURN NULL;
END;
$function$;

DROP TRIGGER IF EXISTS staff_identity_scope_guard ON public.staff;
CREATE TRIGGER staff_identity_scope_guard
BEFORE INSERT OR UPDATE OR DELETE ON public.staff
FOR EACH ROW EXECUTE FUNCTION public.guard_staff_identity_scope();

CREATE OR REPLACE FUNCTION public.is_platform_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  -- One platform-operator authority source: the active River Ways roster.
  -- The legacy platform_admins email table is not an authorization source.
  SELECT COALESCE(public.is_riverways_admin(), false);
$function$;

REVOKE EXECUTE ON FUNCTION public.is_platform_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_platform_admin() TO authenticated, service_role;

-- platform_admins is a legacy compatibility table only. No API role may
-- inspect or mutate the allowlist; the service role provisions it if needed.
-- All platform-operator authorization is resolved by is_riverways_admin().
ALTER TABLE public.platform_admins ENABLE ROW LEVEL SECURITY;
-- Keep RLS enabled without FORCE: postgres owns this legacy table and needs migration-time maintenance.
-- API roles have no grants or policies; service_role bypasses RLS for controlled provisioning.
ALTER TABLE public.platform_admins ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS platform_admins_read ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_write ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_select ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_insert ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_update ON public.platform_admins;
DROP POLICY IF EXISTS platform_admins_delete ON public.platform_admins;

REVOKE ALL ON TABLE public.platform_admins FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.platform_admins TO service_role;

COMMENT ON TABLE public.platform_admins IS
  'Legacy compatibility table only. Platform operator authorization is sourced exclusively from the active River Ways roster via public.is_riverways_admin(). Service-role managed; no client access.';
COMMIT;
