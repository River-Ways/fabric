-- Authority graph: seeding + the approval chain + the self-grant escalation.
--
-- Guards three PRE-EXISTING defects that no existing suite covered, because
-- 46_timesheet_approval_lock.sql drives the lifecycle with a direct
-- `UPDATE timesheets SET status='approved'` and never touches the approvals row
-- the enforcement trigger hangs off.
--
--   1. authority_graph was never populated, so can_approve always returned
--      'no matching authority' and enforce_approval blocked EVERY approval.
--   2. any business member could self-grant unlimited approval authority.
--   3. decide_timesheet never recorded the approver, so the trigger evaluated
--      the REQUESTER's authority instead of the approver's.
--
-- Run against a migrated database. Exits 0 on pass, 3 on failure.
\set ON_ERROR_STOP off

DO $suite$
DECLARE
  v_failures text[] := '{}';
  v_owner_uid uuid := gen_random_uuid();
  v_worker_uid uuid := gen_random_uuid();
  v_outsider_uid uuid := gen_random_uuid();
  v_business uuid;
  v_owner_staff uuid;
  v_worker_staff uuid;
  v_ts uuid := gen_random_uuid();
  v_found int;
  v_actions int;
  v_verdict RECORD;
  v_owner_email text;
  v_worker_email text;
  v_outsider_email text;
BEGIN
  -- Unique per run: a fixed address collides on re-run (users_email_key), which
  -- would make the suite unusable as a negative control -- the second run would
  -- fail for the wrong reason and hide whether the real assertion still fires.
  v_owner_email    := 'suite53-' || replace(v_owner_uid::text, '-', '') || '@example.com';
  v_worker_email   := 'suite53-' || replace(v_worker_uid::text, '-', '') || '@example.com';
  v_outsider_email := 'suite53-' || replace(v_outsider_uid::text, '-', '') || '@example.com';

  INSERT INTO auth.users(id, email) VALUES
    (v_owner_uid,    v_owner_email),
    (v_worker_uid,   v_worker_email),
    (v_outsider_uid, v_outsider_email);

  -- ---- owner onboards through the canonical RPC -------------------------
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_owner_uid, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;
  PERFORM public.create_business_and_owner('Suite53 Biz', 'tech', 'Owner', 'Owner');
  RESET ROLE;

  SELECT s.business_id, s.id INTO v_business, v_owner_staff
  FROM public.staff s WHERE s.user_id = v_owner_uid LIMIT 1;

  IF v_business IS NULL THEN
    RAISE EXCEPTION 'suite53: onboarding did not create a business';
  END IF;

  -- 1. The owner now HAS approval authority (was 0 rows before the fix).
  SELECT count(*) INTO v_found FROM public.authority_graph
  WHERE business_id = v_business AND staff_id = v_owner_staff
    AND entity_type = '*' AND authority_type = 'approve' AND is_active;
  IF v_found < 1 THEN
    v_failures := array_append(v_failures,
      '1. onboarding left the owner with no approval authority (authority_graph unseeded)');
  END IF;

  -- 2. The owner can actually approve.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_owner_uid, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;
  SELECT * INTO v_verdict FROM public.can_approve(v_business, v_owner_staff, 'timesheet', 999999999);
  RESET ROLE;
  IF NOT COALESCE(v_verdict.can, false) THEN
    v_failures := array_append(v_failures,
      format('2. owner cannot approve: can=%s reason=%s', v_verdict.can, v_verdict.reason));
  END IF;

  -- ---- an ordinary staff member ----------------------------------------
  INSERT INTO public.staff(id, user_id, business_id, role, name, full_name, email, active)
  VALUES (gen_random_uuid(), v_worker_uid, v_business, 'staff', 'W', 'W', v_worker_email, true)
  RETURNING id INTO v_worker_staff;

  -- 3. An ordinary staff member does NOT get authority.
  SELECT count(*) INTO v_found FROM public.authority_graph
  WHERE business_id = v_business AND staff_id = v_worker_staff AND is_active;
  IF v_found <> 0 THEN
    v_failures := array_append(v_failures,
      format('3. an ordinary staff member was granted %s authority rows', v_found));
  END IF;

  -- 4. THE ESCALATION. Staff tries to self-grant unlimited authority.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_worker_uid, 'role', 'authenticated')::text, true);
  BEGIN
    SET LOCAL ROLE authenticated;
    INSERT INTO public.authority_graph(business_id, staff_id, entity_type, authority_type, approval_limit, is_active)
    VALUES (v_business, v_worker_staff, 'timesheet', 'approve', NULL, true);
    RESET ROLE;
    -- Reaching here means the write was allowed.
    SELECT count(*) INTO v_found FROM public.authority_graph
    WHERE business_id = v_business AND staff_id = v_worker_staff AND is_active;
    IF v_found > 0 THEN
      v_failures := array_append(v_failures,
        '4. PRIVILEGE ESCALATION: an ordinary staff member self-granted approval authority');
    END IF;
  EXCEPTION WHEN insufficient_privilege THEN
    RESET ROLE;  -- denied, which is correct
  WHEN OTHERS THEN
    RESET ROLE;
    IF SQLSTATE <> '42501' THEN
      v_failures := array_append(v_failures,
        format('4. self-grant raised %s instead of a permission denial', SQLSTATE));
    END IF;
  END;

  -- 5. With no authority, the staff member cannot approve a large amount.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_worker_uid, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;
  SELECT * INTO v_verdict FROM public.can_approve(v_business, v_worker_staff, 'timesheet', 999999999);
  RESET ROLE;
  IF COALESCE(v_verdict.can, false) THEN
    v_failures := array_append(v_failures,
      '5. a staff member with no authority was allowed to approve a large amount');
  END IF;

  -- ---- the full chain: submit, then the owner approves ------------------
  INSERT INTO public.timesheets(id, business_id, staff_id, week_start, week_end, status)
  VALUES (v_ts, v_business, v_worker_staff, current_date - 6, current_date, 'draft');

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_worker_uid, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;
  PERFORM public.submit_timesheet(v_ts, NULL);
  RESET ROLE;

  -- 6. THE REGRESSION. The owner approves through decide_timesheet, which goes
  --    through the approvals gate. Before the fix this raised
  --    'Approval blocked: no matching authority'.
  BEGIN
    PERFORM set_config('request.jwt.claims',
      json_build_object('sub', v_owner_uid, 'role', 'authenticated')::text, true);
    SET LOCAL ROLE authenticated;
    PERFORM public.decide_timesheet(v_ts, 'approved', NULL, 'suite53');
    RESET ROLE;
  EXCEPTION WHEN OTHERS THEN
    RESET ROLE;
    v_failures := array_append(v_failures,
      format('6. owner approval FAILED: %s', SQLERRM));
  END;

  -- 7. The timesheet is approved and locked.
  SELECT count(*) INTO v_found FROM public.timesheets
  WHERE id = v_ts AND status = 'approved' AND locked_at IS NOT NULL;
  IF v_found <> 1 THEN
    v_failures := array_append(v_failures, '7. the timesheet did not reach approved + locked');
  END IF;

  -- 8. The approvals row advanced too -- proof the gate actually ran.
  SELECT count(*) INTO v_found FROM public.approvals a
  JOIN public.timesheets t ON t.approval_id = a.id
  WHERE t.id = v_ts AND a.status = 'approved';
  IF v_found <> 1 THEN
    v_failures := array_append(v_failures, '8. the approvals row did not advance to approved');
  END IF;

  -- 9. The decision was recorded against the real approver.
  SELECT count(*) INTO v_found FROM public.approval_actions aa
  JOIN public.timesheets t ON t.approval_id = aa.approval_id
  WHERE t.id = v_ts AND aa.action = 'approve' AND aa.approver_id = v_owner_staff;
  IF v_found <> 1 THEN
    v_failures := array_append(v_failures,
      '9. the approval was not attributed to the acting owner (audit gap)');
  END IF;

  -- 10. Tenant isolation: an outsider cannot read this business's authority.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_outsider_uid, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_found FROM public.authority_graph WHERE business_id = v_business;
  RESET ROLE;
  IF v_found <> 0 THEN
    v_failures := array_append(v_failures,
      format('10. TENANT LEAK: an outsider read %s authority rows', v_found));
  END IF;

  -- 11. anon cannot execute the seeding RPC.
  SELECT count(*) INTO v_found FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'seed_business_authority'
    AND has_function_privilege('anon', p.oid, 'EXECUTE');
  IF v_found <> 0 THEN
    v_failures := array_append(v_failures, '11. anon can execute seed_business_authority');
  END IF;

  -- 12. Session-required time-tracking RPCs are not exposed to anon.
  SELECT count(*) INTO v_found
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN ('start_time_tracking','stop_time_tracking','get_active_time_entry',
                      'request_time_off','approve_time_off')
    AND has_function_privilege('anon', p.oid, 'EXECUTE');
  IF v_found <> 0 THEN
    v_failures := array_append(v_failures,
      format('12. %s session-required time RPC(s) still executable by anon', v_found));
  END IF;

  -- 13. ...and authenticated still has them.
  SELECT count(*) INTO v_found
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN ('start_time_tracking','stop_time_tracking','get_active_time_entry',
                      'request_time_off','approve_time_off')
    AND has_function_privilege('authenticated', p.oid, 'EXECUTE');
  IF v_found < 5 THEN
    v_failures := array_append(v_failures,
      format('13. only %s/5 time RPCs remain executable by authenticated', v_found));
  END IF;

  -- 14. PUBLIC is revoked too. Functions are granted EXECUTE to PUBLIC by
  --     default and anon INHERITS it, so a REVOKE naming only anon leaves
  --     has_function_privilege('anon', ...) = true. Without this check the
  --     anon assertion above can pass while PUBLIC still exposes the function.
  SELECT count(*) INTO v_found
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN ('start_time_tracking','stop_time_tracking','get_active_time_entry',
                      'request_time_off','approve_time_off')
    AND has_function_privilege('public', p.oid, 'EXECUTE');
  IF v_found <> 0 THEN
    v_failures := array_append(v_failures,
      format('14. %s time RPC(s) still executable by PUBLIC', v_found));
  END IF;

  -- 15. The recorded action value is one the CHECK constraint accepts. The RPC
  --     receives 'approved'/'rejected' but approval_actions only allows
  --     approve/reject, so the mapping is load-bearing -- a wrong map would
  --     abort the decision instead of recording it.
  SELECT count(*) INTO v_found FROM public.approval_actions
  WHERE action IN ('approve','reject','request_info','delegate','escalate');
  SELECT count(*) INTO v_actions FROM public.approval_actions;
  IF v_actions > 0 AND v_found <> v_actions THEN
    v_failures := array_append(v_failures,
      format('15. %s approval_actions row(s) carry an action outside the CHECK vocabulary', v_actions - v_found));
  END IF;

  IF array_length(v_failures, 1) IS NULL THEN
    RAISE NOTICE 'ALL CHECKS PASSED (15/15)';
  ELSE
    RAISE NOTICE 'FAILURES: %', array_to_string(v_failures, ' | ');
    RAISE EXCEPTION 'suite53 failed: % issue(s)', array_length(v_failures, 1);
  END IF;
END;
$suite$;
