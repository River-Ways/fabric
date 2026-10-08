-- Repair the staff active-flag split that breaks row-level security.
--
-- Two flags exist for the same fact, and the chain only creates one of them:
--
--   staff.active     — created by 002_staff_roles_and_permissions.sql
--   staff.is_active  — never created by any migration, yet referenced by
--                      get_current_staff(), deactivate_staff(), offboard_staff()
--                      and two frontend pages
--
-- `get_current_staff()` is the authorization helper behind every tenant-scoped
-- RLS policy. On a database built from the migration chain it fails outright:
--
--   ERROR:  column s.is_active does not exist
--   CONTEXT: PL/pgSQL function get_current_staff() line 3 at RETURN QUERY
--
-- Because that helper backs the policies, the failure is not limited to one
-- feature: tenant isolation cannot be evaluated at all. It stayed hidden because
-- the production database was hand-built with `is_active`, so the column existed
-- where it was exercised — the chain could never reproduce a working database.
--
-- This migration makes the chain authoritative:
--   1. create `staff.is_active`, backfilled from `active`;
--   2. keep the two flags consistent with a trigger, so neither can drift;
--   3. redeclare `get_current_staff()` fail-closed on BOTH flags.
--
-- Fail-closed matters: the previous expression was
-- `COALESCE(s.is_active, s.active, true)`, which returns TRUE when
-- `is_active = true` even if `active = false`. A staff member deactivated
-- through the `active` flag would have kept full access. Requiring both flags
-- not to be false closes that bypass while leaving legacy NULL rows governed by
-- whichever flag is set.

-- ---------- 1. the missing column ----------
ALTER TABLE public.staff ADD COLUMN IF NOT EXISTS is_active BOOLEAN;

-- Backfill only where the canonical flag says otherwise. A staff member
-- deactivated through `active` must stay deactivated.
UPDATE public.staff
   SET is_active = active
 WHERE is_active IS DISTINCT FROM active;

COMMENT ON COLUMN public.staff.is_active IS
  'Legacy alias of staff.active. Kept in sync by trg_staff_active_flag_sync; '
  'authorization requires neither flag to be false.';

-- ---------- 2. keep the flags consistent ----------
CREATE OR REPLACE FUNCTION public.sync_staff_active_flag()
RETURNS trigger
LANGUAGE plpgsql
AS $fn$
BEGIN
  -- Reconcile only the flag that actually changed, so an update touching one
  -- column cannot silently overwrite a deliberate change to the other.
  IF NEW.is_active IS DISTINCT FROM OLD.is_active THEN
    NEW.active := NEW.is_active;
  ELSIF NEW.active IS DISTINCT FROM OLD.active THEN
    NEW.is_active := NEW.active;
  END IF;
  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS trg_staff_active_flag_sync ON public.staff;
CREATE TRIGGER trg_staff_active_flag_sync
  BEFORE UPDATE ON public.staff
  FOR EACH ROW EXECUTE FUNCTION public.sync_staff_active_flag();

-- ---------- 3. fail-closed authorization helper ----------
CREATE OR REPLACE FUNCTION public.get_current_staff()
RETURNS TABLE(id uuid, business_id uuid, role text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $fn$
BEGIN
  RETURN QUERY
  SELECT s.id, s.business_id, s.role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    -- Fail closed: a member is active only when neither flag is false. Legacy
    -- NULL is treated as unset, so whichever flag carries the value governs.
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true);
END;
$fn$;

REVOKE ALL ON FUNCTION public.get_current_staff() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_current_staff() TO authenticated;

-- ---------- verify ----------
DO $verify$
DECLARE
  v_def TEXT;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_schema = 'public' AND table_name = 'staff'
       AND column_name = 'is_active'
  ) THEN
    RAISE EXCEPTION 'staff.is_active was not created';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger
     WHERE tgrelid = 'public.staff'::regclass
       AND tgname = 'trg_staff_active_flag_sync'
       AND NOT tgisinternal
  ) THEN
    RAISE EXCEPTION 'trg_staff_active_flag_sync is missing';
  END IF;

  SELECT pg_get_functiondef('public.get_current_staff()'::regprocedure) INTO v_def;
  IF position('is_active' IN v_def) = 0 OR position('active' IN v_def) = 0 THEN
    RAISE EXCEPTION
      'get_current_staff() does not check both active flags';
  END IF;
END
$verify$;
