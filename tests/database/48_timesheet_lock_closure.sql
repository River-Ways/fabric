-- =============================================================================
-- 48. Timesheet lock bypass regression suite
-- =============================================================================
-- Covers the four paths that survived 20261023100000:
--   B1  reassignment off a locked timesheet (destination-only check)
--   B1b detach to NULL
--   B1c DELETE of an entry on a locked timesheet (TG_OP bug)
--   B2  clearing is_billed / billed_at directly, including via a status update
--   B3  the legitimate correction workflow still works and is audited
--
-- Each exploit is attempted AT THE REAL `authenticated` ROLE with a staff-role
-- session, not as the postgres owner -- otherwise the test proves nothing about
-- what a browser can do. The privileged fixture reset is clearly separated.
--
-- NEGATIVE CONTROL: with 20261023120000 absent (or the trigger bodies reverted),
-- B1/B1c/B2 must fail. Verified against the pre-fix chain: B1 reassignment
-- succeeded (locked source 120 -> 120 with zero entries) and a staff-role user
-- cleared is_billed.
-- =============================================================================

\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_org   UUID := 'e0000000-0000-0000-0000-0000000000f1';
  v_biz   UUID := 'e0000000-0000-0000-0000-0000000000b1';
  v_usr_owner UUID := 'e0000000-0000-0000-0000-000000000001';
  v_usr_staff UUID := 'e0000000-0000-0000-0000-000000000002';
  v_staff_owner UUID := 'e0000000-0000-0000-0000-0000000000a1';
  v_staff_staff UUID := 'e0000000-0000-0000-0000-0000000000a2';
  v_ts_locked   UUID := 'e0000000-0000-0000-0000-0000000000c1';
  v_ts_open     UUID := 'e0000000-0000-0000-0000-0000000000c2';
  v_e1 UUID := 'e0000000-0000-0000-0000-0000000000d1';
  v_e2 UUID := 'e0000000-0000-0000-0000-0000000000d2';
  v_failures TEXT[] := ARRAY[]::TEXT[];
  v_src INT; v_dst INT; v_cnt INT;
  v_billed BOOLEAN; v_billed_at TIMESTAMPTZ; v_locked_at TIMESTAMPTZ;
  v_res JSONB;
BEGIN
  -- ---------------------------------------------------------------------------
  -- Fixtures
  -- ---------------------------------------------------------------------------
  INSERT INTO auth.users(id,email) VALUES
    (v_usr_owner,'lockcl-owner@avz.test'), (v_usr_staff,'lockcl-staff@avz.test')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO organizations(id,name) VALUES (v_org,'LockCl Org') ON CONFLICT (id) DO NOTHING;
  INSERT INTO businesses(id,name,organization_id) VALUES (v_biz,'LockCl Biz',v_org) ON CONFLICT (id) DO NOTHING;
  INSERT INTO staff(id,user_id,business_id,name,email,role,active) VALUES
    (v_staff_owner, v_usr_owner, v_biz,'LockCl Owner','lockcl-owner@avz.test','owner',true),
    (v_staff_staff, v_usr_staff, v_biz,'LockCl Staff','lockcl-staff@avz.test','staff',true)
  ON CONFLICT (id) DO UPDATE SET user_id=EXCLUDED.user_id, business_id=EXCLUDED.business_id;

  -- Self-isolating: clear this suite's residue before asserting. The lock is
  -- one-way for is_billed, so the fixture clears its own state first -- an
  -- entry DELETE would otherwise be refused by the guard under test.
  UPDATE timesheets SET status='draft', is_billed=FALSE, billed_at=NULL, locked_at=NULL
   WHERE id IN (v_ts_locked, v_ts_open);
  DELETE FROM time_entries WHERE timesheet_id IN (v_ts_locked, v_ts_open) OR id IN (v_e1, v_e2);
  DELETE FROM timesheets WHERE id IN (v_ts_locked, v_ts_open);
  DELETE FROM audit_logs WHERE resource_id IN (v_ts_locked, v_ts_open);

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr_owner,'role','authenticated')::text, false);

  INSERT INTO timesheets(id,business_id,staff_id,week_start,week_end,status)
    VALUES (v_ts_locked,v_biz,v_staff_staff,CURRENT_DATE-14,CURRENT_DATE-8,'draft'),
           (v_ts_open,  v_biz,v_staff_staff,CURRENT_DATE-7, CURRENT_DATE-1,'draft');
  INSERT INTO time_entries(id,business_id,staff_id,timesheet_id,date,start_time,end_time,hours,billable,status)
    VALUES (v_e1,v_biz,v_staff_staff,v_ts_locked,CURRENT_DATE-10,NOW()-interval '2 hours',NOW(),2,true,'active');

  SELECT total_minutes INTO v_src FROM timesheets WHERE id=v_ts_locked;
  UPDATE timesheets SET status='approved', approved_at=NOW() WHERE id=v_ts_locked;
  IF v_src IS DISTINCT FROM 120 THEN
    v_failures := array_append(v_failures,
      format('0. fixture: locked total = %s, expected 120', v_src));
  END IF;

  -- ---------------------------------------------------------------------------
  -- B1. Reassignment off a locked timesheet, as the owning staff member
  -- ---------------------------------------------------------------------------
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr_staff,'role','authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  BEGIN
    UPDATE time_entries SET timesheet_id = v_ts_open WHERE id = v_e1;
    -- If it landed, the locked basis lost its entry.
    SELECT total_minutes INTO v_src FROM timesheets WHERE id=v_ts_locked;
    SELECT count(*) INTO v_cnt FROM time_entries WHERE timesheet_id=v_ts_locked;
    v_failures := array_append(v_failures,
      format('B1. entry reassigned off a locked timesheet (locked total %s, entries %s)', v_src, v_cnt));
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;
  RESET ROLE;

  -- ---------------------------------------------------------------------------
  -- B1b. Detach to NULL, as the owning staff member
  -- ---------------------------------------------------------------------------
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr_staff,'role','authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  BEGIN
    UPDATE time_entries SET timesheet_id = NULL WHERE id = v_e1;
    v_failures := array_append(v_failures, 'B1b. entry detached from a locked timesheet');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;
  RESET ROLE;

  -- ---------------------------------------------------------------------------
  -- B1c. DELETE an entry on a locked timesheet (the TG_OP bug)
  -- ---------------------------------------------------------------------------
  SET LOCAL ROLE authenticated;
  BEGIN
    DELETE FROM time_entries WHERE id IN (v_e1, v_e2);
    v_failures := array_append(v_failures, 'B1c. entry DELETEd from a locked timesheet');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;
  RESET ROLE;

  -- The entry must still be attached and the locked total intact.
  SELECT count(*) INTO v_cnt FROM time_entries WHERE id=v_e1 AND timesheet_id=v_ts_locked;
  IF v_cnt <> 1 THEN
    v_failures := array_append(v_failures, 'B1d. the entry is no longer attached to the locked timesheet');
  END IF;
  SELECT total_minutes INTO v_src FROM timesheets WHERE id=v_ts_locked;
  IF v_src IS DISTINCT FROM 120 THEN
    v_failures := array_append(v_failures, format('B1e. locked total drifted to %s', v_src));
  END IF;

  -- ---------------------------------------------------------------------------
  -- B2. Clear the billing flag directly, as an ordinary staff member
  -- ---------------------------------------------------------------------------
  -- Bill it as the owner first (the legitimate path).
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr_owner,'role','authenticated')::text, false);
  PERFORM public.mark_timesheet_billed(v_ts_locked, v_staff_owner);
  SELECT is_billed, billed_at INTO v_billed, v_billed_at FROM timesheets WHERE id=v_ts_locked;
  IF NOT v_billed THEN
    v_failures := array_append(v_failures, 'B2. fixture: mark_timesheet_billed did not set is_billed');
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr_staff,'role','authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  BEGIN
    UPDATE timesheets SET is_billed = FALSE, billed_at = NULL WHERE id = v_ts_locked;
    v_failures := array_append(v_failures, 'B2a. a staff member cleared is_billed directly');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;
  BEGIN
    UPDATE timesheets SET billed_at = NULL WHERE id = v_ts_locked;
    v_failures := array_append(v_failures, 'B2b. a staff member cleared billed_at directly');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;
  -- Combined with a status move, which is the shape an attacker would try.
  BEGIN
    UPDATE timesheets SET status='draft', is_billed=FALSE, billed_at=NULL WHERE id = v_ts_locked;
    v_failures := array_append(v_failures, 'B2c. a staff member cleared the billing state via a status update');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;
  BEGIN
    UPDATE timesheets SET locked_at = NULL WHERE id = v_ts_locked;
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- refused outright: also acceptable
  END;
  RESET ROLE;
  -- Assert the OUTCOME rather than the mechanism: whether the write is refused
  -- or silently re-stamped by lock_timesheet_on_approval, the lock must hold.
  SELECT locked_at INTO v_locked_at FROM timesheets WHERE id=v_ts_locked;
  IF v_locked_at IS NULL THEN
    v_failures := array_append(v_failures, 'B2d. a staff member cleared locked_at directly');
  END IF;

  -- The flags must be untouched.
  SELECT is_billed, billed_at INTO v_billed, v_billed_at FROM timesheets WHERE id=v_ts_locked;
  IF NOT v_billed THEN
    v_failures := array_append(v_failures, 'B2e. is_billed was cleared despite the guard');
  END IF;
  IF v_billed_at IS NULL THEN
    v_failures := array_append(v_failures, 'B2f. billed_at was cleared despite the guard');
  END IF;

  -- ---------------------------------------------------------------------------
  -- B3. The legitimate correction workflow
  -- ---------------------------------------------------------------------------
  -- A staff member may not correct it.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr_staff,'role','authenticated')::text, false);
  BEGIN
    PERFORM public.correct_timesheet_billing(v_ts_locked, 'not allowed for staff');
    v_failures := array_append(v_failures, 'B3a. a staff member invoked correct_timesheet_billing');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;

  -- A reason is required.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr_owner,'role','authenticated')::text, false);
  BEGIN
    PERFORM public.correct_timesheet_billing(v_ts_locked, 'short');
    v_failures := array_append(v_failures, 'B3b. a short reason was accepted');
  EXCEPTION WHEN invalid_parameter_value THEN
    NULL; -- expected
  END;

  -- The owner can correct it, and it is audited.
  BEGIN
    v_res := public.correct_timesheet_billing(v_ts_locked, 'Duplicate invoice INV-1042, voided the billing');
    IF NOT COALESCE((v_res->>'corrected')::BOOLEAN, FALSE) THEN
      v_failures := array_append(v_failures, format('B3c. the owner correction did not apply: %s', v_res::text));
    END IF;
  EXCEPTION WHEN OTHERS THEN
    v_failures := array_append(v_failures,
      format('B3c. the owner could not correct the billing record: %s %s', SQLSTATE, SQLERRM));
  END;

  SELECT is_billed, billed_at INTO v_billed, v_billed_at FROM timesheets WHERE id=v_ts_locked;
  IF v_billed OR v_billed_at IS NOT NULL THEN
    v_failures := array_append(v_failures, 'B3d. the correction did not clear the billing state');
  END IF;
  SELECT count(*) INTO v_cnt FROM audit_logs
   WHERE resource_id = v_ts_locked AND action = 'timesheet.billing_corrected';
  IF v_cnt <> 1 THEN
    v_failures := array_append(v_failures,
      format('B3e. the correction was not audited (audit rows = %s, expected 1)', v_cnt));
  END IF;

  -- ---------------------------------------------------------------------------
  -- B4. The guard is not over-broad: an unlocked timesheet stays fully editable
  -- ---------------------------------------------------------------------------
  -- Entries must remain editable while a timesheet is draft, or the feature is
  -- broken by its own protection. v_e1 is still on the LOCKED timesheet (B1 was
  -- correctly refused), so a fresh entry is used for the normal-work test.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_usr_staff,'role','authenticated')::text, false);
  SET LOCAL ROLE authenticated;
  BEGIN
    INSERT INTO time_entries(id,business_id,staff_id,timesheet_id,date,start_time,end_time,hours,billable,status)
      VALUES (v_e2,v_biz,v_staff_staff,v_ts_open,CURRENT_DATE-3,NOW()-interval '3 hours',NOW(),3,true,'active');
    UPDATE time_entries SET manual_minutes = 240 WHERE id = v_e2;
    SELECT total_minutes INTO v_dst FROM timesheets WHERE id=v_ts_open;
    IF v_dst IS DISTINCT FROM 240 THEN
      v_failures := array_append(v_failures,
        format('B4a. a draft timesheet did not recompute after an edit (total %s, expected 240)', v_dst));
    END IF;
  EXCEPTION WHEN OTHERS THEN
    v_failures := array_append(v_failures,
      format('B4a. a legitimate edit on a draft timesheet was refused: %s', SQLERRM));
  END;

  -- Moving an entry ONTO a locked timesheet must still be refused.
  BEGIN
    UPDATE time_entries SET timesheet_id = v_ts_locked WHERE id = v_e2;
    v_failures := array_append(v_failures, 'B4b. an entry was moved ONTO a locked timesheet');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;
  RESET ROLE;

  -- ---------------------------------------------------------------------------
  -- Cleanup. Privileged teardown, NOT the exploit. The suite clears its own
  -- lock first so it can remove its own rows.
  -- ---------------------------------------------------------------------------
  PERFORM set_config('request.jwt.claims', '', false);
  UPDATE timesheets SET status='draft', is_billed=FALSE, billed_at=NULL, locked_at=NULL
   WHERE id IN (v_ts_locked, v_ts_open);
  DELETE FROM time_entries WHERE id IN (v_e1, v_e2);
  DELETE FROM audit_logs WHERE resource_id IN (v_ts_locked, v_ts_open);
  DELETE FROM timesheets WHERE id IN (v_ts_locked, v_ts_open);

  -- ---------------------------------------------------------------------------
  -- Report
  -- ---------------------------------------------------------------------------
  IF array_length(v_failures, 1) IS NULL THEN
    RAISE NOTICE 'timesheet_lock_closure: ALL CHECKS PASSED';
  ELSE
    RAISE NOTICE 'timesheet_lock_closure: % FAILURE(S)', array_length(v_failures, 1);
    DECLARE f TEXT;
    BEGIN
      FOR f IN SELECT unnest(v_failures) LOOP
        RAISE NOTICE '  FAIL: %', f;
      END LOOP;
    END;
    RAISE EXCEPTION 'timesheet lock closure suite FAILED';
  END IF;
END
$suite$;
