-- Timesheet approval lock and billing flag.
--
-- Adapted from Ever Gauzy's timesheet model (ever-co/ever-gauzy, AGPL-3.0 --
-- studied for the concepts, no code copied). Gauzy carries three financial-
-- integrity fields Avenize has no equivalent of:
--
--   isBilled            the timesheet has been billed; stops double-billing
--   lockedAt            the basis is immutable once approved
--   isEdited / editedAt a post-submission edit is visible, not silent
--
-- THE DEFECT, MEASURED
-- `time_entries_recompute_timesheet` is
--
--   AFTER INSERT OR UPDATE OR DELETE ON time_entries
--   FOR EACH ROW EXECUTE FUNCTION timesheet_recompute_on_entry_change()
--
-- and `recompute_timesheet_totals` sums EVERY entry linked to the timesheet
-- regardless of the timesheet's status. There is no lock on an approved
-- timesheet, no billing link and no edit audit. On the fully-migrated chain,
-- with a real approval:
--
--   approved timesheet total_minutes = 120
--   UPDATE time_entries SET manual_minutes = 4800 WHERE id = <entry>;
--   after editing ONE time entry  = 4800
--   >>> approved basis drifted 120 -> 4800 with no re-approval
--
-- A 40x inflation of an approved record, applied silently. That matters twice
-- over: an approved timesheet is the evidence a payroll run or an invoice is
-- built from, and `is_billed` does not exist, so the same hours can be billed
-- again after an edit.
--
-- THE FIX
-- 1. Additive columns on `timesheets`: locked_at, is_billed, billed_at,
--    edit_count, last_edited_at.
-- 2. `timesheet_is_locked(uuid)` -- approved or billed means immutable.
-- 3. The entry-change trigger REFUSES a write against a locked timesheet
--    instead of recomputing it. An AFTER trigger that raises still rolls back
--    the whole statement, so the entry change does not land either. The
--    remedy is the status the product already has: `reopened` (set by
--    decide_timesheet on rejection) unlocks the week for editing.
-- 4. `recompute_timesheet_totals` keeps the same refusal, so a direct RPC call
--    cannot bypass the trigger, and stamps the edit audit when it does run.
-- 5. `lock_timesheet_on_approval` stamps locked_at on approval and clears it
--    when the timesheet is reopened or returned to draft -- unless it has
--    already been billed, which is a one-way door.
-- 6. `mark_timesheet_billed(uuid, uuid)` records that the hours have been
--    billed, so a second billing run can filter on is_billed.
--
-- Nothing legitimate is refused: entries are editable while a timesheet is
-- draft, reopened or submitted, which is the whole editing window. Only an
-- approved or billed basis is frozen, and reopening restores editability.

-- ---------------------------------------------------------------------------
-- 1. Additive columns
-- ---------------------------------------------------------------------------
ALTER TABLE public.timesheets ADD COLUMN IF NOT EXISTS locked_at TIMESTAMPTZ;
ALTER TABLE public.timesheets ADD COLUMN IF NOT EXISTS is_billed BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE public.timesheets ADD COLUMN IF NOT EXISTS billed_at TIMESTAMPTZ;
ALTER TABLE public.timesheets ADD COLUMN IF NOT EXISTS edit_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.timesheets ADD COLUMN IF NOT EXISTS last_edited_at TIMESTAMPTZ;

COMMENT ON COLUMN public.timesheets.locked_at IS
  'Set when the timesheet is approved. The basis is immutable until it is reopened.';
COMMENT ON COLUMN public.timesheets.is_billed IS
  'The hours have been billed. One-way: prevents the same hours being billed twice.';

-- ---------------------------------------------------------------------------
-- 2. The lock predicate
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.timesheet_is_locked(p_timesheet_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $fn$
  SELECT COALESCE(
           (SELECT t.status = 'approved' OR t.locked_at IS NOT NULL OR t.is_billed
              FROM public.timesheets t WHERE t.id = p_timesheet_id),
           FALSE);
$fn$;

COMMENT ON FUNCTION public.timesheet_is_locked(UUID) IS
  'TRUE when the timesheet basis is immutable (approved or billed).';

-- ---------------------------------------------------------------------------
-- 3. Refuse entry writes against a locked timesheet
-- ---------------------------------------------------------------------------
-- Is the current caller allowed to move the lock/billing flags? A server-side
-- session (trigger, cron, service role -- no auth.uid()) is trusted; a browser
-- session must be an owner, admin or manager of the timesheet's business.
CREATE OR REPLACE FUNCTION public.timesheet_lock_flags_are_privileged(p_business_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_role TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN TRUE;   -- trusted server-side session
  END IF;
  SELECT s.role INTO v_role
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
  LIMIT 1;
  RETURN COALESCE(v_role IN ('owner', 'admin', 'manager'), FALSE);
END;
$fn$;

CREATE OR REPLACE FUNCTION public.timesheet_recompute_on_entry_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_old_ts UUID;
  v_new_ts UUID;
BEGIN
  -- BOTH ends of the move matter. Checking only COALESCE(NEW, OLD) inspected
  -- the DESTINATION, so reassigning an entry OFF a locked timesheet onto an
  -- unlocked one (or detaching it to NULL) moved the hours out of an approved
  -- basis and left the locked timesheet's stored total stale -- measured at
  -- 120 with zero entries left. An approved total must never be silently
  -- reduced, so the SOURCE is refused too.
  v_old_ts := CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE OLD.timesheet_id END;
  v_new_ts := CASE WHEN TG_OP = 'DELETE' THEN NULL ELSE NEW.timesheet_id END;

  IF v_old_ts IS NOT NULL AND public.timesheet_is_locked(v_old_ts) THEN
    RAISE EXCEPTION
      'This timesheet is approved and locked. Reopen it before moving time entries out of it.'
      USING ERRCODE = '42501';
  END IF;

  IF v_new_ts IS NOT NULL AND public.timesheet_is_locked(v_new_ts) THEN
    RAISE EXCEPTION
      'This timesheet is approved and locked. Reopen it before changing time entries.'
      USING ERRCODE = '42501';
  END IF;

  -- Recompute BOTH affected timesheets when an entry moved between them.
  IF v_old_ts IS DISTINCT FROM v_new_ts THEN
    IF v_old_ts IS NOT NULL THEN
      PERFORM public.recompute_timesheet_totals(v_old_ts);
    END IF;
    IF v_new_ts IS NOT NULL THEN
      PERFORM public.recompute_timesheet_totals(v_new_ts);
    END IF;
    RETURN COALESCE(NEW, OLD);
  END IF;

  IF v_new_ts IS NOT NULL THEN
    PERFORM public.recompute_timesheet_totals(v_new_ts);
  END IF;
  RETURN COALESCE(NEW, OLD);
END;
$fn$;

-- ---------------------------------------------------------------------------
-- 4. Recompute keeps the same refusal and records the edit audit
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.recompute_timesheet_totals(p_timesheet_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  mins INTEGER;
  bill_mins INTEGER;
  v_prev INTEGER;
BEGIN
  IF public.timesheet_is_locked(p_timesheet_id) THEN
    RAISE EXCEPTION
      'This timesheet is approved and locked. Reopen it before recomputing totals.'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(SUM(
      COALESCE(manual_minutes,
        CASE WHEN end_time IS NOT NULL THEN
          (EXTRACT(EPOCH FROM (end_time - start_time)) / 60)::INTEGER
        ELSE 0 END)
    ), 0)
  INTO mins
  FROM public.time_entries
  WHERE timesheet_id = p_timesheet_id AND status <> 'discarded';

  SELECT COALESCE(SUM(
      CASE WHEN billable THEN
        COALESCE(manual_minutes,
          CASE WHEN end_time IS NOT NULL THEN
            (EXTRACT(EPOCH FROM (end_time - start_time)) / 60)::INTEGER
          ELSE 0 END)
      ELSE 0 END
    ), 0)
  INTO bill_mins
  FROM public.time_entries
  WHERE timesheet_id = p_timesheet_id AND status <> 'discarded';

  SELECT total_minutes INTO v_prev FROM public.timesheets WHERE id = p_timesheet_id;

  UPDATE public.timesheets
  SET total_minutes = mins,
      billable_minutes = bill_mins,
      -- The edit audit: only counts a change that actually moved the total, so
      -- a no-op write does not inflate it.
      edit_count = edit_count + CASE WHEN v_prev IS DISTINCT FROM mins THEN 1 ELSE 0 END,
      last_edited_at = CASE WHEN v_prev IS DISTINCT FROM mins THEN NOW() ELSE last_edited_at END
  WHERE id = p_timesheet_id;
END;
$fn$;

-- ---------------------------------------------------------------------------
-- 5. Stamp and clear the lock as the status moves
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.lock_timesheet_on_approval()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
BEGIN
  IF NEW.status = 'approved' THEN
    NEW.locked_at := COALESCE(NEW.locked_at, NOW());
    NEW.approved_at := COALESCE(NEW.approved_at, NOW());
  ELSIF NEW.status IN ('draft', 'reopened', 'rejected') THEN
    -- Reopening restores editability, unless the hours were already billed.
    IF NOT COALESCE(NEW.is_billed, FALSE) THEN
      NEW.locked_at := NULL;
    END IF;
  END IF;

  -- The billing state is a ONE-WAY door. `mark_timesheet_billed` is the only
  -- legitimate writer, and it is role-gated -- but the table-level UPDATE
  -- privilege let a member of staff clear the flag directly and re-open a
  -- billed basis for a second invoice. Enforced here so it holds regardless of
  -- which grant path reached the row. Measured before this check: an
  -- authenticated `staff` user cleared is_billed on their own timesheet.
  IF NOT public.timesheet_lock_flags_are_privileged(NEW.business_id) THEN
    IF COALESCE(OLD.is_billed, FALSE) AND NOT COALESCE(NEW.is_billed, FALSE) THEN
      RAISE EXCEPTION
        'A billed timesheet cannot be un-billed. This requires an owner, admin or manager.'
        USING ERRCODE = '42501';
    END IF;
    IF OLD.billed_at IS NOT NULL AND NEW.billed_at IS NULL THEN
      RAISE EXCEPTION
        'The billing record on a timesheet cannot be cleared.'
        USING ERRCODE = '42501';
    END IF;
    IF OLD.locked_at IS NOT NULL AND NEW.locked_at IS NULL
       AND NEW.status NOT IN ('draft', 'reopened', 'rejected') THEN
      RAISE EXCEPTION
        'A locked timesheet cannot be unlocked directly. Reopen it instead.'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS timesheets_lock_on_approval ON public.timesheets;
CREATE TRIGGER timesheets_lock_on_approval
  BEFORE UPDATE ON public.timesheets
  FOR EACH ROW EXECUTE FUNCTION public.lock_timesheet_on_approval();

-- ---------------------------------------------------------------------------
-- 6. Record that the hours were billed
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.mark_timesheet_billed(
  p_timesheet_id UUID,
  p_by UUID DEFAULT NULL
)
RETURNS TABLE(id UUID, is_billed BOOLEAN, billed_at TIMESTAMPTZ)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  ts RECORD;
  v_staff RECORD;
BEGIN
  SELECT s.id, s.business_id, s.role INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND COALESCE(s.active, true)
  LIMIT 1;

  IF auth.uid() IS NOT NULL THEN
    IF v_staff.id IS NULL THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
    IF p_by IS NOT NULL AND p_by IS DISTINCT FROM v_staff.id THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  SELECT t.* INTO ts FROM public.timesheets t WHERE t.id = p_timesheet_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet not found' USING ERRCODE = 'P0002';
  END IF;

  IF v_staff.id IS NOT NULL THEN
    IF ts.business_id IS DISTINCT FROM v_staff.business_id THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
    -- Billing is a finance action.
    IF v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  -- Only approved hours may be billed: the basis has to have been signed off.
  IF ts.status <> 'approved' THEN
    RAISE EXCEPTION 'Only an approved timesheet can be billed' USING ERRCODE = '22023';
  END IF;

  -- Idempotent: billing the same hours twice is a no-op, not a second charge.
  IF ts.is_billed THEN
    RETURN QUERY SELECT ts.id, ts.is_billed, ts.billed_at;
    RETURN;
  END IF;

  UPDATE public.timesheets t
  SET is_billed = TRUE, billed_at = NOW(), locked_at = COALESCE(t.locked_at, NOW())
  WHERE t.id = p_timesheet_id;

  RETURN QUERY
    SELECT t.id, t.is_billed, t.billed_at FROM public.timesheets t WHERE t.id = p_timesheet_id;
END;
$fn$;

REVOKE ALL ON FUNCTION public.mark_timesheet_billed(UUID, UUID) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.mark_timesheet_billed(UUID, UUID) TO authenticated;

COMMENT ON FUNCTION public.mark_timesheet_billed(UUID, UUID) IS
  'Marks an approved timesheet as billed and freezes its basis. Owner/admin/manager only. Idempotent: billing the same hours again returns the existing record.';

-- ---------------------------------------------------------------------------
-- 7. Backfill: any timesheet already approved is locked from now on
-- ---------------------------------------------------------------------------
UPDATE public.timesheets t
SET locked_at = COALESCE(t.locked_at, t.approved_at, t.updated_at, NOW())
WHERE t.status = 'approved' AND t.locked_at IS NULL;

-- ---------------------------------------------------------------------------
-- 8. Approving and un-approving are manager actions
-- ---------------------------------------------------------------------------
-- The lock above stops an approved BASIS from changing, but nothing stopped the
-- STATUS from being reset. `TimeTracking.tsx submitWeek` upserts
-- `status: 'draft'` with `onConflict: 'staff_id,week_start'`, so re-submitting a
-- week that was already approved overwrote the approval back to draft -- which
-- cleared locked_at and handed the drift straight back. A direct client UPDATE
-- of `timesheets.status` could do the same.
--
-- This trigger closes both: moving a timesheet INTO or OUT OF 'approved'
-- requires owner/admin/manager in that business. Everything else (draft ->
-- submitted, reopened -> submitted) is unchanged.
--
-- decide_timesheet already requires owner/admin/manager and runs as SECURITY
-- DEFINER with the real caller in auth.uid(), so its rejection path
-- (approved -> reopened is not reached; submitted -> rejected -> reopened)
-- still passes. A service-role/cron session carries no auth.uid() and is
-- trusted, so it is not gated.
CREATE OR REPLACE FUNCTION public.enforce_timesheet_status_authorization()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_staff RECORD;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
    RETURN NEW;
  END IF;

  -- Only the approval boundary is privileged. Ordinary lifecycle moves
  -- (draft -> submitted, reopened -> submitted) keep working for the owner of
  -- the timesheet, which is what submit_timesheet already enforces.
  IF NEW.status = 'approved' OR OLD.status = 'approved' THEN
    IF auth.uid() IS NULL THEN
      RETURN NEW; -- trusted server-side session
    END IF;

    SELECT s.id, s.business_id, s.role INTO v_staff
    FROM public.staff s
    WHERE s.user_id = auth.uid() AND COALESCE(s.active, true)
    LIMIT 1;

    IF v_staff.id IS NULL
       OR v_staff.business_id IS DISTINCT FROM NEW.business_id
       OR v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
      RAISE EXCEPTION
        'Only an owner, admin or manager can approve or reopen a timesheet'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS timesheets_enforce_status_authorization ON public.timesheets;
CREATE TRIGGER timesheets_enforce_status_authorization
  BEFORE UPDATE ON public.timesheets
  FOR EACH ROW EXECUTE FUNCTION public.enforce_timesheet_status_authorization();

COMMENT ON FUNCTION public.enforce_timesheet_status_authorization() IS
  'Requires owner/admin/manager to move a timesheet into or out of approved, so an approval cannot be reset by the employee it belongs to.';
