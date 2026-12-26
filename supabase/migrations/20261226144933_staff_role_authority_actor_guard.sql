-- Close the staff role/member-kind escalation path.
--
-- The previous trigger only checked whether an owner/admin existed anywhere
-- in OLD.business_id. Because SECURITY DEFINER bypasses RLS, that did not
-- authenticate the actor. A regular member with staff_self_update could
-- therefore promote their own row whenever the business had an owner/admin.
--
-- Resolve the actor from auth.uid() AND the target business, then authorize
-- the actual caller. Preserve the owner-only boundary for owner privileges and
-- the invariant that a business cannot lose its final active owner.

CREATE OR REPLACE FUNCTION public.enforce_staff_role_immutability()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'pg_catalog', 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
  v_actor public.staff%ROWTYPE;
BEGIN
  IF NEW.role IS DISTINCT FROM OLD.role
     OR NEW.member_kind IS DISTINCT FROM OLD.member_kind THEN

    SELECT s.*
      INTO v_actor
    FROM public.staff AS s
    WHERE s.user_id = (SELECT auth.uid())
      AND s.business_id = OLD.business_id
      AND COALESCE(s.is_active, s.active, true) = true
    ORDER BY s.created_at NULLS LAST, s.id
    LIMIT 1;

    IF NOT FOUND OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin') THEN
      RAISE EXCEPTION
        'Only an active owner or admin of this business may change staff role or member kind.'
        USING ERRCODE = '42501';
    END IF;

    IF NEW.member_kind IS DISTINCT FROM OLD.member_kind THEN
      IF NEW.member_kind = 'owner' AND v_actor.role <> 'owner' THEN
        RAISE EXCEPTION 'Only an owner may grant owner member kind.'
          USING ERRCODE = '42501';
      END IF;

      IF OLD.member_kind = 'owner'
         AND NEW.member_kind IS DISTINCT FROM 'owner'
         AND v_actor.role <> 'owner' THEN
        RAISE EXCEPTION 'Only an owner may remove owner member kind.'
          USING ERRCODE = '42501';
      END IF;

      IF OLD.member_kind = 'owner'
         AND NEW.member_kind <> 'owner'
         AND NOT EXISTS (
           SELECT 1
           FROM public.staff AS other_owner
           WHERE other_owner.business_id = OLD.business_id
             AND other_owner.id <> OLD.id
             AND other_owner.member_kind = 'owner'
             AND COALESCE(other_owner.is_active, other_owner.active, true) = true
         ) THEN
        RAISE EXCEPTION 'A business must always have at least one active owner.'
          USING ERRCODE = '23514';
      END IF;
    END IF;

    IF NEW.role IS DISTINCT FROM OLD.role THEN
      IF NEW.role = 'owner' AND v_actor.role <> 'owner' THEN
        RAISE EXCEPTION 'Only an owner may grant the owner role.'
          USING ERRCODE = '42501';
      END IF;

      IF OLD.role = 'owner'
         AND NEW.role IS DISTINCT FROM 'owner'
         AND v_actor.role <> 'owner' THEN
        RAISE EXCEPTION 'Only an owner may change an owner role.'
          USING ERRCODE = '42501';
      END IF;

      IF OLD.role = 'owner'
         AND NEW.role <> 'owner'
         AND NOT EXISTS (
           SELECT 1
           FROM public.staff AS other_owner
           WHERE other_owner.business_id = OLD.business_id
             AND other_owner.id <> OLD.id
             AND other_owner.role = 'owner'
             AND COALESCE(other_owner.is_active, other_owner.active, true) = true
         ) THEN
        RAISE EXCEPTION 'A business must always have at least one active owner role.'
          USING ERRCODE = '23514';
      END IF;
    END IF;
  END IF;

  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION public.enforce_staff_role_immutability() IS
  'Authorizes role/member_kind changes against auth.uid() in the same business; owner elevation and removal remain owner-only.';
