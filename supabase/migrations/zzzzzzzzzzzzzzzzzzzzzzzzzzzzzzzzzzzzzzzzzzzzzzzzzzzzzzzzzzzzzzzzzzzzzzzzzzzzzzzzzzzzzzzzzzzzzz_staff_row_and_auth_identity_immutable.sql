-- Prevent browser roles, including business owners/admins, from reassigning
-- a staff row's primary identity or linked authentication identity.
BEGIN;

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

  -- Row and authentication identities are immutable to every browser role,
  -- including owners/admins. Reassigning either can hijack or orphan an account.
  IF TG_OP = 'UPDATE'
     AND (NEW.id IS DISTINCT FROM OLD.id OR NEW.user_id IS DISTINCT FROM OLD.user_id) THEN
    RAISE EXCEPTION 'Staff row and authentication identity cannot be reassigned'
      USING ERRCODE = '42501';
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

DO $verify$
DECLARE v_definition text;
BEGIN
  SELECT pg_get_functiondef('public.guard_staff_identity_scope()'::regprocedure)
    INTO v_definition;
  IF position('NEW.id IS DISTINCT FROM OLD.id' IN v_definition) = 0
     OR position('NEW.user_id IS DISTINCT FROM OLD.user_id' IN v_definition) = 0
     OR position('Staff row and authentication identity cannot be reassigned' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'Staff identity guard does not protect immutable row/authentication identity';
  END IF;
END;
$verify$;

COMMIT;
