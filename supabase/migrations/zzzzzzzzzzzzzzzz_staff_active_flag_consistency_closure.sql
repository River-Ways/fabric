-- Close the staff active-flag drift that re-opens the deactivation bypass.
--
-- Two columns encode the same fact: staff.active (002) and staff.is_active
-- (backfilled by 20261008202000_staff_active_identity_repair.sql). That repair
-- made get_current_staff() -- the helper behind every tenant RLS policy --
-- require BOTH flags not to be false, and added trg_staff_active_flag_sync to
-- keep the columns equal. Two holes remained:
--
--   1. The sync trigger fired BEFORE UPDATE only. A staff row INSERTed with one
--      flag false and the other left at its `true` default kept them divergent.
--      The reader that used the fail-open expression then reported the disabled
--      member as active, and the handful of policies that test a single flag
--      (workflows, services, sarah_action_*, sarah_specialist_runs) disagreed
--      with get_current_staff() about the same person.
--
--   2. get_current_membership() still used COALESCE(is_active,active,true), the
--      exact expression the repair migration replaced in get_current_staff()
--      because it returns TRUE when is_active=true even though active=false.
--      It is the function the client identity path calls
--      (src/lib/AuthContext.tsx), so a drifted row resolved as an active member.
--
-- Enforcing the invariant at the row level for INSERT and UPDATE makes the
-- fail-open COALESCE in the other membership helpers unreachable (the flags can
-- no longer disagree), and get_current_membership() is made fail-closed in its
-- own right so a drifted row cannot resurrect access even if one is introduced
-- by a future path that bypasses the trigger.
--
-- Idempotent: CREATE OR REPLACE / DROP TRIGGER IF EXISTS.

-- ---------- 1. keep the flags equal on INSERT as well as UPDATE ----------
CREATE OR REPLACE FUNCTION public.sync_staff_active_flag()
RETURNS trigger
LANGUAGE plpgsql
AS $fn$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    -- Reconcile only the flag that actually changed, so an update touching one
    -- column cannot silently overwrite a deliberate change to the other.
    IF NEW.is_active IS DISTINCT FROM OLD.is_active THEN
      NEW.active := NEW.is_active;
    ELSIF NEW.active IS DISTINCT FROM OLD.active THEN
      NEW.is_active := NEW.active;
    END IF;
    RETURN NEW;
  END IF;

  -- INSERT has no OLD. Never create a row whose two flags disagree, and never
  -- let a supplied deactivation be overridden by the other column's default.
  IF NEW.active IS DISTINCT FROM NEW.is_active THEN
    IF NEW.active = false OR NEW.is_active = false THEN
      NEW.active := false;
      NEW.is_active := false;
    ELSE
      NEW.active := COALESCE(NEW.active, NEW.is_active);
      NEW.is_active := NEW.active;
    END IF;
  END IF;
  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS trg_staff_active_flag_sync ON public.staff;
CREATE TRIGGER trg_staff_active_flag_sync
  BEFORE INSERT OR UPDATE ON public.staff
  FOR EACH ROW EXECUTE FUNCTION public.sync_staff_active_flag();

-- ---------- 2. fail-closed membership resolver ----------
-- Signature unchanged: the client still receives a row so it can tell a
-- deactivated member apart from a non-member, but is_active now reflects the
-- fail-closed rule instead of returning TRUE for a half-deactivated row.
CREATE OR REPLACE FUNCTION public.get_current_membership()
RETURNS TABLE(id uuid,business_id uuid,role text,is_active boolean)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
BEGIN
  RETURN QUERY
  SELECT s.id, s.business_id, s.role,
         COALESCE(s.is_active, true) AND COALESCE(s.active, true)
  FROM public.staff s
  WHERE s.user_id = auth.uid();
END;
$function$;
REVOKE ALL ON FUNCTION public.get_current_membership() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_current_membership() TO authenticated;

-- ---------- 3. verify ----------
DO $verify$
DECLARE
  v_def TEXT;
  v_tg  INTEGER;
BEGIN
  SELECT count(*) INTO v_tg
  FROM pg_trigger
  WHERE tgrelid = 'public.staff'::regclass
    AND tgname = 'trg_staff_active_flag_sync'
    AND NOT tgisinternal
    AND (tgtype & 4) = 4   -- TRIGGER_TYPE_INSERT
    AND (tgtype & 16) = 16 -- TRIGGER_TYPE_UPDATE
    AND tgtype < 64;       -- not a statement-level trigger
  IF v_tg <> 1 THEN
    RAISE EXCEPTION 'trg_staff_active_flag_sync does not fire BEFORE INSERT OR UPDATE';
  END IF;

  SELECT pg_get_functiondef('public.sync_staff_active_flag()'::regprocedure) INTO v_def;
  IF position('INSERT' IN upper(v_def)) = 0 THEN
    RAISE EXCEPTION 'sync_staff_active_flag() does not handle INSERT';
  END IF;

  SELECT pg_get_functiondef('public.get_current_membership()'::regprocedure) INTO v_def;
  IF position('AND' IN upper(v_def)) = 0
     OR position('COALESCE(S.IS_ACTIVE, TRUE) AND COALESCE(S.ACTIVE, TRUE)' IN upper(v_def)) = 0 THEN
    RAISE EXCEPTION 'get_current_membership() is not fail-closed on both flags';
  END IF;
END
$verify$;
