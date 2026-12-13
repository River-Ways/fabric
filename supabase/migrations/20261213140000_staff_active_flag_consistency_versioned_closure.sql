-- Versioned production replay of the staff active-flag consistency closure.
--
-- The canonical last-in-chain closure remains
-- zzzzzzzzzzzzzzzz_staff_active_flag_consistency_closure.sql. The production
-- migration ledger does not contain that non-timestamped filename, so this
-- timestamped, idempotent copy ensures db push can apply the same repair to
-- already-provisioned environments. Keep both definitions aligned.
--
-- Canonical rule: a member is active only when BOTH legacy and current flags
-- are not false. Deactivation through either flag must be honoured.

-- 1. Reconcile historical drift before installing the write invariant.
DROP TRIGGER IF EXISTS trg_staff_active_flag_sync ON public.staff;

UPDATE public.staff
   SET active    = COALESCE(active, true) AND COALESCE(is_active, true),
       is_active = COALESCE(active, true) AND COALESCE(is_active, true)
 WHERE active IS DISTINCT FROM is_active;

-- 2. Keep both columns equal on INSERT and UPDATE.
CREATE OR REPLACE FUNCTION public.sync_staff_active_flag()
RETURNS trigger
LANGUAGE plpgsql
AS $fn$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF NEW.is_active IS DISTINCT FROM OLD.is_active THEN
      NEW.active := NEW.is_active;
    ELSIF NEW.active IS DISTINCT FROM OLD.active THEN
      NEW.is_active := NEW.active;
    END IF;
    RETURN NEW;
  END IF;

  NEW.active    := COALESCE(NEW.active, true) AND COALESCE(NEW.is_active, true);
  NEW.is_active := NEW.active;
  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS trg_staff_active_flag_sync ON public.staff;
CREATE TRIGGER trg_staff_active_flag_sync
  BEFORE INSERT OR UPDATE ON public.staff
  FOR EACH ROW EXECUTE FUNCTION public.sync_staff_active_flag();

-- 3. Make the canonical client membership resolver fail closed independently
-- of the trigger, so a future drift path cannot resurrect a deactivated user.
CREATE OR REPLACE FUNCTION public.get_current_membership()
RETURNS TABLE(id uuid,business_id uuid,role text,is_active boolean)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','storage','pg_temp'
AS $function$
BEGIN
  RETURN QUERY
  SELECT s.id, s.business_id, s.role,
         COALESCE(s.is_active, true) AND COALESCE(s.active, true)
  FROM public.staff AS s
  WHERE s.user_id = auth.uid();
END;
$function$;

REVOKE ALL ON FUNCTION public.get_current_membership() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_current_membership() FROM anon;
GRANT EXECUTE ON FUNCTION public.get_current_membership() TO authenticated;

-- 4. Self-assert the critical invariants; abort rather than certify a partial fix.
DO $verify$
DECLARE
  v_def text;
  v_trigger_count integer;
  v_drift bigint;
BEGIN
  SELECT count(*) INTO v_drift
  FROM public.staff
  WHERE active IS DISTINCT FROM is_active;
  IF v_drift <> 0 THEN
    RAISE EXCEPTION 'staff active-flag closure left % divergent row(s)', v_drift;
  END IF;

  SELECT count(*) INTO v_trigger_count
  FROM pg_trigger
  WHERE tgrelid = 'public.staff'::regclass
    AND tgname = 'trg_staff_active_flag_sync'
    AND NOT tgisinternal
    AND (tgtype & 4) = 4
    AND (tgtype & 16) = 16
    AND tgtype < 64;
  IF v_trigger_count <> 1 THEN
    RAISE EXCEPTION 'staff active-flag trigger must fire BEFORE INSERT OR UPDATE';
  END IF;

  SELECT pg_get_functiondef('public.get_current_membership()'::regprocedure) INTO v_def;
  IF position('COALESCE(S.IS_ACTIVE, TRUE) AND COALESCE(S.ACTIVE, TRUE)' IN upper(v_def)) = 0 THEN
    RAISE EXCEPTION 'get_current_membership is not fail-closed on both active flags';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.get_current_membership()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.get_current_membership()', 'EXECUTE') THEN
    RAISE EXCEPTION 'get_current_membership grants are not authenticated-only';
  END IF;
END
$verify$;
