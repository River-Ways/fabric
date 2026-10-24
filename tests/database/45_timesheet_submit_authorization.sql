-- =============================================================================
-- Timesheet submission authorization + the anon-reachable writer closure
-- =============================================================================
-- Guards two defect classes found together:
--
--  1. submit_timesheet could never succeed (the RETURNS TABLE output column
--     `id` shadowed the column, so `WHERE id = p_timesheet_id` raised
--     "column reference id is ambiguous" and rolled the whole call back). The
--     failure masked a missing authorization check: p_submitter_id was written
--     into the approvals row unchecked, and the 998 blanket grant made the
--     function callable by anon.
--
--  2. 23 SECURITY DEFINER writers were executable by anon with no
--     authorization expression. send_notification was confirmed by exploit to
--     let an unauthenticated caller write a notification into any user's feed.
--
-- Detection must be dynamic: the point of both defects is that a static read of
-- the migration text said everything was fine. Every assertion below performs a
-- real call against a real database.
--
-- Negative control: reverting either migration makes this file fail.
--   * revert 20261023090000 -> assertion 3 fails with 42702 (ambiguous id)
--   * revert zzzz...anon_reachable_writer_closure -> assertions 8-10 fail
-- =============================================================================
\set ON_ERROR_STOP on

DO $suite$
DECLARE
  -- Tenant A (the victim) and tenant B (the outsider)
  v_a_org   UUID := 'a0000000-0000-0000-0000-00000000000a';
  v_b_org   UUID := 'b0000000-0000-0000-0000-00000000000b';
  v_a_biz   UUID := 'a0000000-0000-0000-0000-0000000000d1';
  v_b_biz   UUID := 'b0000000-0000-0000-0000-0000000000d1';
  v_a_user  UUID := 'a0000000-0000-0000-0000-000000000001';
  v_b_user  UUID := 'b0000000-0000-0000-0000-000000000001';
  v_mgr_user UUID := 'a0000000-0000-0000-0000-000000000002';
  v_a_staff UUID := 'a0000000-0000-0000-0000-0000000000a1';
  v_b_staff UUID := 'b0000000-0000-0000-0000-0000000000a1';
  v_mgr_staff UUID := 'a0000000-0000-0000-0000-0000000000a2';
  v_ts      UUID := 'a0000000-0000-0000-0000-0000000000c1';
  v_ts2     UUID := 'a0000000-0000-0000-0000-0000000000c2';
  v_res     RECORD;
  v_failures TEXT[] := ARRAY[]::TEXT[];
  v_note    TEXT;
  v_mins    INTEGER;
  v_status  TEXT;
BEGIN
  -- ---------------------------------------------------------------------------
  -- Fixture: two isolated tenants, one owner in A, one staff in B, one manager in A
  -- ---------------------------------------------------------------------------
  INSERT INTO auth.users (id, email) VALUES
    (v_a_user,   'ts-owner-a@avz.test'),
    (v_b_user,   'ts-outsider-b@avz.test'),
    (v_mgr_user, 'ts-manager-a@avz.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO organizations (id, name) VALUES
    (v_a_org, 'TS Suite Org A'), (v_b_org, 'TS Suite Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO businesses (id, name, organization_id) VALUES
    (v_a_biz, 'TS Suite Biz A', v_a_org), (v_b_biz, 'TS Suite Biz B', v_b_org)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO staff (id, user_id, business_id, name, email, role, active) VALUES
    (v_a_staff,   v_a_user,   v_a_biz, 'A Owner',   'ts-owner-a@avz.test',   'owner',   true),
    (v_mgr_staff, v_mgr_user, v_a_biz, 'A Manager', 'ts-manager-a@avz.test', 'manager', true),
    (v_b_staff,   v_b_user,   v_b_biz, 'B Staff',   'ts-outsider-b@avz.test', 'staff',  true)
  ON CONFLICT (id) DO UPDATE SET user_id = EXCLUDED.user_id, business_id = EXCLUDED.business_id;

  -- Clear this suite's own residue before asserting. A journey test that
  -- reuses rows a previous run left behind cannot detect the defect it exists
  -- for: the first draft of this file passed against the original buggy
  -- function because a prior run had already left the timesheet submitted.
  DELETE FROM approvals
   WHERE entity_type = 'timesheet' AND entity_id IN (v_ts, v_ts2);
  DELETE FROM time_entries WHERE timesheet_id IN (v_ts, v_ts2);
  DELETE FROM timesheets WHERE id IN (v_ts, v_ts2);

  INSERT INTO timesheets (id, business_id, staff_id, week_start, week_end, status) VALUES
    (v_ts,  v_a_biz, v_a_staff, CURRENT_DATE - 7,  CURRENT_DATE - 1, 'draft'),
    (v_ts2, v_a_biz, v_a_staff, CURRENT_DATE - 14, CURRENT_DATE - 8, 'draft');

  -- ---------------------------------------------------------------------------
  -- 1-3. The member journey must WORK (defect 1: it previously never could)
  -- ---------------------------------------------------------------------------
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a_user, 'role', 'authenticated')::text, false);

  BEGIN
    SELECT * INTO v_res FROM public.submit_timesheet(v_ts, v_a_staff);
    IF v_res.status <> 'submitted' THEN
      v_failures := array_append(v_failures, format('1. member submit returned status=%s, expected submitted', v_res.status));
    END IF;
    IF v_res.approval_id IS NULL THEN
      v_failures := array_append(v_failures, '2. member submit created no approvals row');
    END IF;
  EXCEPTION WHEN OTHERS THEN
    v_failures := array_append(v_failures, format('3. member submit raised %s: %s (expected success)', SQLSTATE, SQLERRM));
  END;

  -- The status change and the linked-entry lock must have committed.
  SELECT status INTO v_status FROM public.timesheets WHERE id = v_ts;
  IF v_status IS DISTINCT FROM 'submitted' THEN
    v_failures := array_append(v_failures, format('4. timesheet status after submit = %s, expected submitted', v_status));
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.approvals
                  WHERE entity_id = v_ts AND entity_type = 'timesheet') THEN
    v_failures := array_append(v_failures, '5. no approvals row linked to the submitted timesheet');
  END IF;

  -- ---------------------------------------------------------------------------
  -- 6. Cross-tenant: a member of business B may not submit A's timesheet
  -- ---------------------------------------------------------------------------
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_b_user, 'role', 'authenticated')::text, false);
  BEGIN
    SELECT * INTO v_res FROM public.submit_timesheet(v_ts2, v_a_staff);
    v_failures := array_append(v_failures, '6. OUTSIDER submitted another tenant''s timesheet (must raise 42501)');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;

  -- ---------------------------------------------------------------------------
  -- 7. Attribution: a member may not attribute a submission to someone else
  -- ---------------------------------------------------------------------------
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a_user, 'role', 'authenticated')::text, false);
  BEGIN
    SELECT * INTO v_res FROM public.submit_timesheet(v_ts2, v_mgr_staff);
    v_failures := array_append(v_failures, '7. caller attributed a submission to another staff member (must raise 42501)');
  EXCEPTION WHEN insufficient_privilege THEN
    NULL; -- expected
  END;

  -- ---------------------------------------------------------------------------
  -- 8-10. The anon writer closure: an unauthenticated caller must be refused
  -- ---------------------------------------------------------------------------
  PERFORM set_config('request.jwt.claims', '', false);

  BEGIN
    SET LOCAL ROLE anon;
    PERFORM public.send_notification(v_b_user, 'phish', 'Account locked', 'Click here');
    RESET ROLE;
    v_failures := array_append(v_failures, '8. ANON injected a notification (must be permission denied)');
  EXCEPTION WHEN insufficient_privilege THEN
    RESET ROLE;
  END;

  BEGIN
    SET LOCAL ROLE anon;
    PERFORM public.update_account_balances('a0000000-0000-0000-0000-0000000000e1');
    RESET ROLE;
    v_failures := array_append(v_failures, '9. ANON reached update_account_balances (must be permission denied)');
  EXCEPTION WHEN insufficient_privilege THEN
    RESET ROLE;
  END;

  BEGIN
    SET LOCAL ROLE anon;
    SELECT * INTO v_res FROM public.submit_timesheet(v_ts2, v_a_staff);
    RESET ROLE;
    v_failures := array_append(v_failures, '10. ANON submitted a timesheet (must be permission denied)');
  EXCEPTION WHEN insufficient_privilege THEN
    RESET ROLE;
  END;

  -- ---------------------------------------------------------------------------
  -- 11-12. The internal caller must still work after the anon revoke
  -- ---------------------------------------------------------------------------
  -- recompute_timesheet_totals is invoked by submit_timesheet and by the
  -- time_entries trigger; both run as the owner, which keeps EXECUTE.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_a_user, 'role', 'authenticated')::text, false);
  BEGIN
    PERFORM public.recompute_timesheet_totals(v_ts);
  EXCEPTION WHEN OTHERS THEN
    v_failures := array_append(v_failures, format('11. internal recompute_timesheet_totals broke: %s %s', SQLSTATE, SQLERRM));
  END;

  -- The trigger path: writing a time entry recomputes the parent timesheet.
  BEGIN
    INSERT INTO public.time_entries (business_id, staff_id, timesheet_id, date, start_time, end_time, hours, billable, status)
    VALUES (v_a_biz, v_a_staff, v_ts, CURRENT_DATE - 3,
            NOW() - interval '90 minutes', NOW(), 1.5, true, 'active');
    SELECT total_minutes INTO v_mins FROM public.timesheets WHERE id = v_ts;
    IF v_mins IS NULL OR v_mins < 90 THEN
      v_failures := array_append(v_failures, format('12. time_entries trigger did not recompute (total_minutes=%s)', v_mins));
    END IF;
  EXCEPTION WHEN OTHERS THEN
    v_failures := array_append(v_failures, format('12. time_entries trigger path broke: %s %s', SQLSTATE, SQLERRM));
  END;

  -- ---------------------------------------------------------------------------
  -- Report
  -- ---------------------------------------------------------------------------
  IF array_length(v_failures, 1) IS NULL THEN
    RAISE NOTICE 'timesheet_submit_authorization: ALL CHECKS PASSED (12/12)';
  ELSE
    RAISE NOTICE 'timesheet_submit_authorization: % FAILURE(S)', array_length(v_failures, 1);
    FOR v_note IN SELECT unnest(v_failures) LOOP
      RAISE NOTICE '  FAIL: %', v_note;
    END LOOP;
    RAISE EXCEPTION 'timesheet submission authorization suite FAILED';
  END IF;
END
$suite$;
