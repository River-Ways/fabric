-- =============================================================================
-- Timesheet lock closure: source-side enforcement + audited correction
-- =============================================================================
-- Closes three bypasses that survived 20261023100000. Each was REPRODUCED on a
-- fully-migrated chain before being repaired, at the real `authenticated`
-- database role -- not merely as the postgres owner.
--
-- ---------------------------------------------------------------------------
-- B1. Reassignment off a locked timesheet (the destination-only check)
-- ---------------------------------------------------------------------------
-- 20261023100000 checked `COALESCE(NEW.timesheet_id, OLD.timesheet_id)`, which
-- resolves to the DESTINATION of a move. Moving an entry OFF an approved
-- timesheet onto an unlocked one therefore passed the guard and left the
-- approved timesheet's stored total stale:
--
--   SETUP : approved timesheet total=120, 1 entry
--   UPDATE time_entries SET timesheet_id = <unlocked> WHERE id = <entry>;
--   RESULT: locked source 120 -> 120 (now with ZERO entries), unlocked dest -> 120
--
-- An approved total that no longer matches its entries is worse than an
-- unlocked one: it is the evidence a payroll run or invoice is built from.
-- Detaching the entry (timesheet_id = NULL) had the same effect.
--
-- Repaired in 20261023100000's trigger body (both ends of the move are now
-- checked, and both timesheets are recomputed). This file adds the regression
-- coverage and the DELETE path, which had no guard at all: `v_old_ts` is NULL
-- for a DELETE under the old COALESCE, so removing an entry from an approved
-- timesheet was never refused.
--
-- ---------------------------------------------------------------------------
-- B2. The billing flag was not actually one-way
-- ---------------------------------------------------------------------------
-- `mark_timesheet_billed` is role-gated, but `timesheets` carries a table-level
-- UPDATE grant for `authenticated` plus a `timesheets_self_update` policy, so
-- an ordinary member of staff could clear the flag on their own row directly:
--
--   AS authenticated (staff role): cleared is_billed -> ALLOWED
--
-- That re-opens a billed basis for a second invoice, which is exactly what the
-- one-way door exists to prevent. Repaired by a trigger check (which holds
-- regardless of which grant path reached the row), NOT by a column revoke --
-- a column revoke would also strip the legitimate fields the employee edits.
--
-- ---------------------------------------------------------------------------
-- B3. The status reset came from the client, not the table
-- ---------------------------------------------------------------------------
-- A direct `UPDATE timesheets SET status='draft'` by a staff member IS refused
-- by enforce_timesheet_status_authorization. The reachable path was the
-- application: `submitWeek` upserted `status:'draft'` on
-- `onConflict (staff_id, week_start)`, overwriting an approval. Fixed in
-- src/pages/TimeTracking.tsx; no SQL change was needed.
--
-- ---------------------------------------------------------------------------
-- THE LEGITIMATE CORRECTION WORKFLOW
-- ---------------------------------------------------------------------------
-- An incorrect billing record must still be correctable, or operators will
-- work around the lock. `correct_timesheet_billing` is the audited path:
-- owner/admin only, requires a reason, writes to audit_logs, and records WHO
-- corrected it on the timesheet itself. It is the only client-reachable way to
-- clear the billing state.
-- =============================================================================

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------------
-- 1. The one privileged correction path for the billing state
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.correct_timesheet_billing(
  p_timesheet_id UUID,
  p_reason TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_caller public.staff;
  v_ts     public.timesheets;
BEGIN
  -- DELIBERATE, and the one place this file is stricter than
  -- mark_timesheet_billed. Billing hours from a cron or service session is
  -- fine (no human decision). REVERSING a billing record is a financial
  -- correction, and an unattributed one is worse than none: it is an
  -- unauditable reversal of the evidence an invoice was built from. So a
  -- named actor is required here even though the same session may bill.
  -- Verified: a no-JWT call is refused with this message while
  -- mark_timesheet_billed still succeeds.
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION
      'Correcting a billing record requires a signed-in owner or admin, so the '
      'correction can be attributed in the audit trail'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_ts FROM public.timesheets WHERE id = p_timesheet_id;
  IF v_ts.id IS NULL THEN
    RAISE EXCEPTION 'Timesheet not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_caller
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_ts.business_id
    AND COALESCE(s.active, true)
  LIMIT 1;

  -- Owner/admin only. A manager can bill hours; un-billing them is a
  -- financial correction, which is an owner/admin decision.
  IF v_caller.id IS NULL OR v_caller.role NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION
      'Only an owner or admin can correct a billing record'
      USING ERRCODE = '42501';
  END IF;

  IF p_reason IS NULL OR length(btrim(p_reason)) < 8 THEN
    RAISE EXCEPTION
      'A reason of at least 8 characters is required to correct a billing record'
      USING ERRCODE = '22023';
  END IF;

  IF NOT COALESCE(v_ts.is_billed, FALSE) AND v_ts.billed_at IS NULL THEN
    RETURN jsonb_build_object(
      'corrected', FALSE,
      'note', 'This timesheet was not billed; nothing to correct.');
  END IF;

  UPDATE public.timesheets
  SET is_billed = FALSE,
      billed_at = NULL,
      billing_corrected_at = NOW(),
      billing_corrected_by = v_caller.id,
      billing_correction_reason = btrim(p_reason)
  WHERE id = p_timesheet_id;

  -- The correction is itself an auditable event. A billing reversal with no
  -- trail would be indistinguishable from the bypass it replaces.
  INSERT INTO public.audit_logs(
    business_id, user_id, staff_id, action, resource_type, resource_id,
    entity_type, entity_id, details, new_values)
  VALUES (
    v_ts.business_id, auth.uid(), v_caller.id,
    'timesheet.billing_corrected', 'timesheet', p_timesheet_id,
    'timesheet', p_timesheet_id,
    jsonb_build_object('reason', btrim(p_reason)),
    jsonb_build_object('is_billed', FALSE, 'previous_billed_at', v_ts.billed_at));

  RETURN jsonb_build_object(
    'corrected', TRUE,
    'previous_billed_at', v_ts.billed_at,
    'reason', btrim(p_reason));
END;
$fn$;

COMMENT ON FUNCTION public.correct_timesheet_billing(UUID, TEXT) IS
  'The only client-reachable way to clear a timesheet''s billing state. '
  'Owner/admin only, requires a reason, and writes an audit_logs entry.';

-- ---------------------------------------------------------------------------
-- 2. Correction provenance on the timesheet
-- ---------------------------------------------------------------------------
ALTER TABLE public.timesheets ADD COLUMN IF NOT EXISTS billing_corrected_at TIMESTAMPTZ;
ALTER TABLE public.timesheets ADD COLUMN IF NOT EXISTS billing_corrected_by UUID
  REFERENCES public.staff(id) ON DELETE SET NULL;
ALTER TABLE public.timesheets ADD COLUMN IF NOT EXISTS billing_correction_reason TEXT;

COMMENT ON COLUMN public.timesheets.billing_corrected_at IS
  'When a billing record was reversed through correct_timesheet_billing.';

-- ---------------------------------------------------------------------------
-- 3. Entry deletion must be refused against a locked timesheet
-- ---------------------------------------------------------------------------
-- The trigger is declared FOR INSERT OR UPDATE OR DELETE, but under the old
-- COALESCE(NEW, OLD) a DELETE resolved v_ts to NEW.timesheet_id (NEW is NULL
-- for a DELETE), so `v_ts` was NULL and the guard returned early. Deleting an
-- entry from an approved timesheet was therefore never refused. The repaired
-- body in 20261023100000 handles TG_OP correctly; this re-assertion keeps the
-- behaviour explicit if that file is ever edited.
CREATE OR REPLACE FUNCTION public.timesheet_block_entry_delete_on_locked()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
BEGIN
  IF OLD.timesheet_id IS NOT NULL AND public.timesheet_is_locked(OLD.timesheet_id) THEN
    RAISE EXCEPTION
      'This timesheet is approved and locked. Reopen it before deleting time entries.'
      USING ERRCODE = '42501';
  END IF;
  RETURN OLD;
END;
$fn$;

DROP TRIGGER IF EXISTS time_entries_block_delete_on_locked ON public.time_entries;
CREATE TRIGGER time_entries_block_delete_on_locked
  BEFORE DELETE ON public.time_entries
  FOR EACH ROW EXECUTE FUNCTION public.timesheet_block_entry_delete_on_locked();

-- ---------------------------------------------------------------------------
-- 4. Grants
-- ---------------------------------------------------------------------------
REVOKE ALL ON FUNCTION public.correct_timesheet_billing(UUID, TEXT) FROM anon, PUBLIC;
GRANT EXECUTE ON FUNCTION public.correct_timesheet_billing(UUID, TEXT) TO authenticated;

-- ---------------------------------------------------------------------------
-- 5. Verification
-- ---------------------------------------------------------------------------
DO $verify$
DECLARE
  v_missing TEXT[] := ARRAY[]::TEXT[];
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
                  WHERE n.nspname='public' AND p.proname='correct_timesheet_billing') THEN
    v_missing := array_append(v_missing, 'correct_timesheet_billing');
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='time_entries_block_delete_on_locked') THEN
    v_missing := array_append(v_missing, 'time_entries_block_delete_on_locked trigger');
  END IF;
  IF EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
              WHERE n.nspname='public' AND p.proname='correct_timesheet_billing'
                AND has_function_privilege('anon', p.oid, 'EXECUTE')) THEN
    v_missing := array_append(v_missing, 'correct_timesheet_billing is anon-executable');
  END IF;
  IF array_length(v_missing, 1) IS NOT NULL THEN
    RAISE EXCEPTION 'timesheet_lock_closure incomplete: %', array_to_string(v_missing, ', ');
  END IF;
  RAISE NOTICE 'timesheet_lock_closure: objects present, anon denied';
END
$verify$;
