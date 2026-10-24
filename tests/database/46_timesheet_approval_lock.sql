-- =============================================================================
-- Timesheet approval lock, billing flag and edit audit
-- =============================================================================
-- Adapted from Ever Gauzy's timesheet model (ever-co/ever-gauzy, AGPL-3.0 --
-- concepts only, no code copied). Gauzy carries isBilled, lockedAt and
-- isEdited/editedAt; Avenize had none of them.
--
-- The defect this guards, MEASURED before the fix:
--
--   approved timesheet total_minutes = 120
--   UPDATE time_entries SET manual_minutes = 4800 WHERE id = <entry>;
--   after editing ONE time entry  = 4800
--   >>> approved basis drifted 120 -> 4800 with no re-approval
--
-- The entry-change trigger was AFTER INSERT OR UPDATE OR DELETE with no status
-- check, so an approved basis could be inflated 40x silently. An approved
-- timesheet is the evidence a payroll run or an invoice is built from.
--
-- Negative control: dropping the timesheets_lock_on_approval trigger and
-- restoring the unguarded recompute makes assertions 4-6 fail (the drift is
-- accepted again). Assertion 10 fails if is_billed is made reversible.
-- =============================================================================
\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_org   UUID := 'f0000000-0000-0000-0000-00000000000f';
  v_biz   UUID := 'f0000000-0000-0000-0000-0000000000b1';
  v_usr   UUID := 'f0000000-0000-0000-0000-000000000001';
  v_staff UUID := 'f0000000-0000-0000-0000-0000000000a1';
  v_usr2  UUID := 'f0000000-0000-0000-0000-000000000002';
  v_staff2 UUID := 'f0000000-0000-0000-0000-0000000000a2';
  v_ts    UUID := 'f0000000-0000-0000-0000-0000000000c1';
  v_e1    UUID := 'f0000000-0000-0000-0000-0000000000d1';
  v_failures TEXT[] := ARRAY[]::TEXT[];
  v_mins  INTEGER;
  v_edits INTEGER;
  v_locked TIMESTAMPTZ;
  v_res   RECORD;
BEGIN
  INSERT INTO auth.users(id,email) VALUES
    (v_usr,'lock-owner@avz.test'), (v_usr2,'lock-staff@avz.test')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO organizations(id,name) VALUES (v_org,'Lock Org') ON CONFLICT (id) DO NOTHING;
  INSERT INTO businesses(id,name,organization_id) VALUES (v_biz,'Lock Biz',v_org) ON CONFLICT (id) DO NOTHING;
  INSERT INTO staff(id,user_id,business_id,name,email,role,active) VALUES
    (v_staff,  v_usr,  v_biz,'Lock Owner','lock-owner@avz.test','owner',true),
    (v_staff2, v_usr2, v_biz,'Lock Staff','lock-staff@avz.test','staff',true)
  ON CONFLICT (id) DO UPDATE SET user_id=EXCLUDED.user_id, business_id=EXCLUDED.business_id;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr,'role','authenticated')::text, false);

  -- Self-isolating: clear this suite's residue before asserting.
  -- The lock is deliberately one-way for `is_billed`, so the fixture has to
  -- clear its OWN lock state before it can delete its entries -- the entry
  -- delete would otherwise be refused by the very guard under test.
  UPDATE timesheets SET status='draft', is_billed=FALSE, locked_at=NULL WHERE id=v_ts;
  DELETE FROM approvals WHERE entity_type='timesheet' AND entity_id=v_ts;
  DELETE FROM time_entries WHERE timesheet_id=v_ts;
  DELETE FROM timesheets WHERE id=v_ts;

  INSERT INTO timesheets(id,business_id,staff_id,week_start,week_end,status)
    VALUES (v_ts,v_biz,v_staff,CURRENT_DATE-7,CURRENT_DATE-1,'draft');
  INSERT INTO time_entries(id,business_id,staff_id,timesheet_id,date,start_time,end_time,hours,billable,status)
    VALUES (v_e1,v_biz,v_staff,v_ts,CURRENT_DATE-3,NOW()-interval '2 hours',NOW(),2,true,'active');

  -- ---------------------------------------------------------------------------
  -- 1-2. Draft is editable and the edit is audited
  -- ---------------------------------------------------------------------------
  SELECT total_minutes, edit_count INTO v_mins, v_edits FROM timesheets WHERE id=v_ts;
  IF v_mins IS DISTINCT FROM 120 THEN
    v_failures := array_append(v_failures, format('1. draft recompute = %s, expected 120', v_mins));
  END IF;
  IF v_edits IS NULL OR v_edits < 1 THEN
    v_failures := array_append(v_failures, format('2. edit_count = %s, expected >= 1 after a real change', v_edits));
  END IF;

  -- ---------------------------------------------------------------------------
  -- 3. A no-op write must NOT inflate the edit audit
  -- ---------------------------------------------------------------------------
  SELECT edit_count INTO v_edits FROM timesheets WHERE id=v_ts;
  PERFORM recompute_timesheet_totals(v_ts);
  PERFORM recompute_timesheet_totals(v_ts);
  IF (SELECT edit_count FROM timesheets WHERE id=v_ts) IS DISTINCT FROM v_edits THEN
    v_failures := array_append(v_failures, '3. edit_count changed on a no-op recompute');
  END IF;

  -- ---------------------------------------------------------------------------
  -- 4-5. Submit, approve, then the basis must be frozen
  -- ---------------------------------------------------------------------------
  PERFORM submit_timesheet(v_ts, v_staff);
  UPDATE timesheets SET status='approved' WHERE id=v_ts;

  SELECT locked_at INTO v_locked FROM timesheets WHERE id=v_ts;
  IF v_locked IS NULL THEN
    v_failures := array_append(v_failures, '4. approval did not stamp locked_at');
  END IF;

  BEGIN
    UPDATE time_entries SET manual_minutes = 4800 WHERE id = v_e1;
    v_failures := array_append(v_failures, '5. LOCK BYPASSED: an approved basis accepted an entry edit (the 120 -> 4800 drift)');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected: the trigger refuses and rolls the statement back
  END;

  -- ---------------------------------------------------------------------------
  -- 6. The total must be unchanged after the refused edit
  -- ---------------------------------------------------------------------------
  SELECT total_minutes INTO v_mins FROM timesheets WHERE id=v_ts;
  IF v_mins IS DISTINCT FROM 120 THEN
    v_failures := array_append(v_failures, format('6. approved basis drifted to %s despite the lock', v_mins));
  END IF;

  -- ---------------------------------------------------------------------------
  -- 7. A direct recompute RPC call cannot bypass the trigger
  -- ---------------------------------------------------------------------------
  BEGIN
    PERFORM recompute_timesheet_totals(v_ts);
    v_failures := array_append(v_failures, '7. recompute_timesheet_totals accepted a locked timesheet');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;

  -- ---------------------------------------------------------------------------
  -- 8. Reopening restores editability (the product already has this status)
  -- ---------------------------------------------------------------------------
  UPDATE timesheets SET status='reopened' WHERE id=v_ts;
  IF (SELECT locked_at FROM timesheets WHERE id=v_ts) IS NOT NULL THEN
    v_failures := array_append(v_failures, '8. reopening did not clear locked_at');
  END IF;
  BEGIN
    UPDATE time_entries SET manual_minutes = 180 WHERE id = v_e1;
    SELECT total_minutes INTO v_mins FROM timesheets WHERE id=v_ts;
    IF v_mins IS DISTINCT FROM 180 THEN
      v_failures := array_append(v_failures, format('8b. reopened edit did not recompute (total=%s, expected 180)', v_mins));
    END IF;
  EXCEPTION WHEN OTHERS THEN
    v_failures := array_append(v_failures, format('8c. reopened timesheet refused an edit: %s %s', SQLSTATE, SQLERRM));
  END;

  -- ---------------------------------------------------------------------------
  -- 9-12. Billing: approved-only, role-gated, idempotent, one-way
  -- ---------------------------------------------------------------------------
  -- 9. An unapproved timesheet cannot be billed.
  UPDATE timesheets SET status='reopened' WHERE id=v_ts;
  UPDATE time_entries SET manual_minutes = NULL WHERE id=v_e1;
  BEGIN
    PERFORM mark_timesheet_billed(v_ts, v_staff);
    v_failures := array_append(v_failures, '9. an unapproved timesheet was billed');
  EXCEPTION WHEN invalid_parameter_value THEN
    NULL; -- expected 22023
  END;

  -- 10. An ordinary staff member may not bill.
  UPDATE timesheets SET status='approved' WHERE id=v_ts;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr2,'role','authenticated')::text, false);
  BEGIN
    PERFORM mark_timesheet_billed(v_ts, v_staff2);
    v_failures := array_append(v_failures, '10. an ordinary staff member billed a timesheet');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;

  -- 11. The owner bills once, and billing is idempotent.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr,'role','authenticated')::text, false);
  SELECT * INTO v_res FROM mark_timesheet_billed(v_ts, v_staff);
  IF NOT v_res.is_billed THEN
    v_failures := array_append(v_failures, '11. owner billing did not set is_billed');
  END IF;
  SELECT * INTO v_res FROM mark_timesheet_billed(v_ts, v_staff);
  IF (SELECT count(*) FROM timesheets WHERE id=v_ts AND is_billed) <> 1 THEN
    v_failures := array_append(v_failures, '11b. billing the same hours twice changed the record');
  END IF;

  -- 12. Billed is a one-way door: reopening must NOT unlock it.
  UPDATE timesheets SET status='reopened' WHERE id=v_ts;
  IF (SELECT locked_at FROM timesheets WHERE id=v_ts) IS NULL THEN
    v_failures := array_append(v_failures, '12. reopening unlocked a BILLED timesheet (double-billing hole)');
  END IF;
  BEGIN
    UPDATE time_entries SET manual_minutes = 9999 WHERE id = v_e1;
    v_failures := array_append(v_failures, '12b. a billed timesheet accepted an entry edit');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;

  -- ---------------------------------------------------------------------------
  -- 13. The employee cannot reset an approval on their own timesheet
  -- ---------------------------------------------------------------------------
  -- submitWeek upserts status:'draft' with onConflict 'staff_id,week_start', so
  -- before this guard a re-submit of an approved week silently overwrote the
  -- approval back to draft and cleared locked_at, handing the drift back.
  -- The transition that matters is approved -> draft, so put the timesheet back
  -- in the approved state first (as the owner, which is allowed).
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr,'role','authenticated')::text, false);
  BEGIN
    UPDATE timesheets SET status='approved' WHERE id=v_ts;
  EXCEPTION WHEN OTHERS THEN
    v_failures := array_append(v_failures, format('13a. the owner could not re-approve: %s %s', SQLSTATE, SQLERRM));
  END;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr2,'role','authenticated')::text, false);
  BEGIN
    UPDATE timesheets SET status='draft' WHERE id=v_ts;
    v_failures := array_append(v_failures, '13. an ordinary staff member reset an approved timesheet to draft');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;

  -- The manager can still reopen it (the legitimate path).
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr,'role','authenticated')::text, false);
  BEGIN
    UPDATE timesheets SET status='reopened' WHERE id=v_ts;
  EXCEPTION WHEN OTHERS THEN
    v_failures := array_append(v_failures, format('13b. the owner could not reopen: %s %s', SQLSTATE, SQLERRM));
  END;

  -- ---------------------------------------------------------------------------
  -- Report
  -- ---------------------------------------------------------------------------
  IF array_length(v_failures, 1) IS NULL THEN
    RAISE NOTICE 'timesheet_approval_lock: ALL CHECKS PASSED';
  ELSE
    RAISE NOTICE 'timesheet_approval_lock: % FAILURE(S)', array_length(v_failures, 1);
    DECLARE f TEXT;
    BEGIN
      FOR f IN SELECT unnest(v_failures) LOOP
        RAISE NOTICE '  FAIL: %', f;
      END LOOP;
    END;
    RAISE EXCEPTION 'timesheet approval lock suite FAILED';
  END IF;
END
$suite$;
