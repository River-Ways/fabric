-- Permit one tightly scoped platform-only staff mutation through the
-- staff identity trigger: beta cohort assignment by an AAL2-verified
-- River Ways operator. This does not grant tenant or general staff authority.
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
       AND NULLIF(current_setting('request.jwt.claims', true), '') IS NULL
       AND current_user IN ('postgres', 'supabase_admin')
     )
     OR current_user = 'service_role'
     OR auth.jwt()->>'role' = 'service_role'
     OR (
       TG_OP = 'INSERT'
       AND current_user IN ('postgres', 'supabase_admin')
       AND current_setting('app.avenize_staff_invite_verified', true) = 'true'
       AND pg_trigger_depth() = 1
     ) THEN
    IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
    RETURN NEW;
  END IF;

  -- The marker alone is not authority. The current request must independently
  -- pass the protected roster + AAL2 gate, and the only changed data field
  -- may be is_beta_tester. This prevents the scoped exception becoming a
  -- general platform-admin bypass of tenant identity/role/activation guards.
  IF TG_OP = 'UPDATE'
     AND current_setting('app.avenize_platform_beta_update_verified', true) = 'true'
     AND public.is_riverways_admin() IS TRUE
     AND (to_jsonb(NEW) - ARRAY['is_beta_tester', 'updated_at']::text[])
         IS NOT DISTINCT FROM
         (to_jsonb(OLD) - ARRAY['is_beta_tester', 'updated_at']::text[]) THEN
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
      IF NEW.role IN ('owner', 'admin', 'manager')
         OR NEW.member_kind IN ('owner', 'admin')
         OR NEW.active_role IN ('owner', 'admin', 'manager') THEN
        RAISE EXCEPTION 'Managers cannot create elevated administrative or manager staff' USING ERRCODE = '42501';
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
            'full_name', 'avatar_url', 'phone', 'date_of_birth', 'bio', 'hobbies',
            'location', 'pronouns', 'emergency_contact', 'updated_at'
          ]::text[])
         IS DISTINCT FROM
         (to_jsonb(OLD) - ARRAY[
            'full_name', 'avatar_url', 'phone', 'date_of_birth', 'bio', 'hobbies',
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

CREATE OR REPLACE FUNCTION public.set_staff_beta_tester(
  p_staff_id uuid,
  p_is_beta_tester boolean
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_previous_context text;
  v_updated boolean;
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RAISE EXCEPTION 'River Ways platform administrator with verified MFA required'
      USING ERRCODE = '42501';
  END IF;

  v_previous_context := current_setting('app.avenize_platform_beta_update_verified', true);
  PERFORM set_config('app.avenize_platform_beta_update_verified', 'true', true);

  UPDATE public.staff
     SET is_beta_tester = p_is_beta_tester
   WHERE id = p_staff_id;
  v_updated := FOUND;

  PERFORM set_config(
    'app.avenize_platform_beta_update_verified',
    COALESCE(v_previous_context, ''),
    true
  );

  RETURN v_updated;
END;
$function$;

REVOKE ALL ON FUNCTION public.set_staff_beta_tester(uuid, boolean)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.set_staff_beta_tester(uuid, boolean)
  TO authenticated;

DO $verify$
DECLARE
  v_guard text;
  v_beta_rpc text;
BEGIN
  SELECT pg_get_functiondef('public.guard_staff_identity_scope()'::regprocedure)
    INTO v_guard;
  SELECT pg_get_functiondef('public.set_staff_beta_tester(uuid,boolean)'::regprocedure)
    INTO v_beta_rpc;

  IF position('app.avenize_platform_beta_update_verified' IN v_guard) = 0
     OR position('public.is_riverways_admin()' IN v_guard) = 0
     OR position('is_beta_tester' IN v_guard) = 0 THEN
    RAISE EXCEPTION 'Staff identity guard lacks the scoped AAL2 beta-cohort exception';
  END IF;
  IF position('set_config' IN v_beta_rpc) = 0
     OR position('app.avenize_platform_beta_update_verified' IN v_beta_rpc) = 0
     OR position('public.is_riverways_admin()' IN v_beta_rpc) = 0 THEN
    RAISE EXCEPTION 'Beta cohort RPC lacks the scoped platform verification context';
  END IF;
END;
$verify$;
