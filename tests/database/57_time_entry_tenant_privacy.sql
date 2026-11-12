-- Time-entry tenant privacy and guarded mutation regression.
BEGIN;

INSERT INTO public.organizations (id, name)
VALUES ('77777777-7777-7777-7777-777777777777', 'Time Entry Privacy Test');
INSERT INTO public.businesses (id, name, organization_id, timezone)
VALUES
 ('77777777-0000-0000-0000-000000000001', 'Time Entry Business A', '77777777-7777-7777-7777-777777777777', 'Africa/Lagos'),
 ('77777777-0000-0000-0000-000000000002', 'Time Entry Business B', '77777777-7777-7777-7777-777777777777', 'Africa/Lagos');

INSERT INTO auth.users (id, email)
VALUES
 ('77777777-7777-7777-7777-777777777701', 'time-owner@test.invalid'),
 ('77777777-7777-7777-7777-777777777702', 'time-employee@test.invalid'),
 ('77777777-7777-7777-7777-777777777703', 'time-manager@test.invalid'),
 ('77777777-7777-7777-7777-777777777704', 'time-peer@test.invalid'),
 ('77777777-7777-7777-7777-777777777705', 'time-outsider@test.invalid');

INSERT INTO public.staff (id, business_id, user_id, email, name, role, active)
VALUES
 ('77777777-0000-0000-0000-000000000101', '77777777-0000-0000-0000-000000000001', '77777777-7777-7777-7777-777777777701', 'time-owner@test.invalid', 'Time Owner', 'owner', TRUE),
 ('77777777-0000-0000-0000-000000000102', '77777777-0000-0000-0000-000000000001', '77777777-7777-7777-7777-777777777702', 'time-employee@test.invalid', 'Time Employee', 'staff', TRUE),
 ('77777777-0000-0000-0000-000000000103', '77777777-0000-0000-0000-000000000001', '77777777-7777-7777-7777-777777777703', 'time-manager@test.invalid', 'Time Manager', 'manager', TRUE),
 ('77777777-0000-0000-0000-000000000104', '77777777-0000-0000-0000-000000000001', '77777777-7777-7777-7777-777777777704', 'time-peer@test.invalid', 'Time Peer', 'staff', TRUE),
 ('77777777-0000-0000-0000-000000000105', '77777777-0000-0000-0000-000000000002', '77777777-7777-7777-7777-777777777705', 'time-outsider@test.invalid', 'Time Outsider', 'staff', TRUE);

INSERT INTO public.time_entries (
  id, business_id, staff_id, description, start_time, end_time, is_manual, billable, status
) VALUES
 ('77777777-0000-0000-0000-000000000201', '77777777-0000-0000-0000-000000000001',
  '77777777-0000-0000-0000-000000000102', 'Employee private entry',
  NOW() - INTERVAL '2 hours', NOW() - INTERVAL '1 hour', TRUE, TRUE, 'stopped'),
 ('77777777-0000-0000-0000-000000000202', '77777777-0000-0000-0000-000000000001',
  '77777777-0000-0000-0000-000000000104', 'Peer private entry',
  NOW() - INTERVAL '3 hours', NOW() - INTERVAL '2 hours', TRUE, FALSE, 'stopped');

-- Ordinary employees can see only their own records, not peers in the same business.
SELECT set_config('request.jwt.claims', json_build_object('sub','77777777-7777-7777-7777-777777777702','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $employee_privacy$
BEGIN
  IF (SELECT count(*) FROM public.time_entries) <> 1
     OR NOT EXISTS (SELECT 1 FROM public.time_entries WHERE id = '77777777-0000-0000-0000-000000000201') THEN
    RAISE EXCEPTION 'TEST FAIL: employee time-entry visibility is not claimant-only';
  END IF;
  IF (SELECT count(*) FROM public.get_time_entries_range(CURRENT_DATE - 1, CURRENT_DATE + 1)) <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: legacy range RPC did not remain claimant-scoped';
  END IF;
  BEGIN
    INSERT INTO public.time_entries (business_id, staff_id, description, start_time, end_time, is_manual, status)
    VALUES ('77777777-0000-0000-0000-000000000001',
      '77777777-0000-0000-0000-000000000102', 'direct insert',
      NOW() - INTERVAL '1 hour', NOW(), TRUE, 'stopped');
    RAISE EXCEPTION 'TEST FAIL: authenticated client inserted time entry directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct time-entry insert denied';
  END;
  BEGIN
    UPDATE public.time_entries SET description = 'tampered'
    WHERE id = '77777777-0000-0000-0000-000000000201';
    RAISE EXCEPTION 'TEST FAIL: authenticated client updated time entry directly';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: direct time-entry update denied';
  END;
  BEGIN
    PERFORM public.start_time_tracking('77777777-0000-0000-0000-000000000002', 'wrong business');
    RAISE EXCEPTION 'TEST FAIL: timer started in a business without membership';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business timer start denied';
  END;
  BEGIN
    PERFORM public.add_manual_time_entry(
      '77777777-0000-0000-0000-000000000001', 'invalid duration',
      NOW() - INTERVAL '26 hours', NOW(), TRUE, '{}'::TEXT[]
    );
    RAISE EXCEPTION 'TEST FAIL: manual entry longer than 24 hours accepted';
  EXCEPTION WHEN SQLSTATE '22023' THEN
    RAISE NOTICE 'PASS: invalid manual duration rejected';
  END;
END
$employee_privacy$;
RESET ROLE;

-- Managers can inspect their own business's time entries, not another tenant.
SELECT set_config('request.jwt.claims', json_build_object('sub','77777777-7777-7777-7777-777777777703','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $manager_visibility$
BEGIN
  IF (SELECT count(*) FROM public.time_entries) <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: authorized manager cannot view business time entries';
  END IF;
  RAISE NOTICE 'PASS: manager visibility remains business-scoped';
END
$manager_visibility$;
RESET ROLE;

-- An unrelated tenant member must not see either business A time entry.
SELECT set_config('request.jwt.claims', json_build_object('sub','77777777-7777-7777-7777-777777777705','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $tenant_isolation$
BEGIN
  IF (SELECT count(*) FROM public.time_entries) <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: cross-business time-entry visibility detected';
  END IF;
  RAISE NOTICE 'PASS: cross-business time-entry isolation';
END
$tenant_isolation$;
RESET ROLE;

DO $policy_inventory$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'time_entries'
      AND policyname IN (
        'Time entries view own', 'Time entries view business', 'Time entries manage',
        'Staff can access time entries', 'Business members can view time entries',
        'Business members can insert time entries', 'Business members can update time entries'
      )
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: permissive legacy time-entry policy remains';
  END IF;
  RAISE NOTICE 'PASS: legacy broad time-entry policies removed';
END
$policy_inventory$;


-- Legacy duplicate active timers must be stopped without a multi-row RETURNING failure.
INSERT INTO public.time_entries (
  id, business_id, staff_id, description, start_time, end_time, is_manual, billable, status
) VALUES
 ('77777777-0000-0000-0000-000000000203', '77777777-0000-0000-0000-000000000001',
  '77777777-0000-0000-0000-000000000102', 'Legacy active timer A',
  NOW() - INTERVAL '2 hours', NULL, FALSE, TRUE, 'active'),
 ('77777777-0000-0000-0000-000000000204', '77777777-0000-0000-0000-000000000001',
  '77777777-0000-0000-0000-000000000102', 'Legacy active timer B',
  NOW() - INTERVAL '1 hour', NULL, FALSE, TRUE, 'active');

SELECT set_config('request.jwt.claims', json_build_object('sub','77777777-7777-7777-7777-777777777702','role','authenticated')::TEXT, FALSE);
SET LOCAL ROLE authenticated;
DO $duplicate_active_timers$
DECLARE
  v_duration INTEGER;
BEGIN
  v_duration := public.stop_time_tracking('77777777-0000-0000-0000-000000000001');
  IF EXISTS (
    SELECT 1 FROM public.time_entries
    WHERE staff_id = '77777777-0000-0000-0000-000000000102'
      AND business_id = '77777777-0000-0000-0000-000000000001'
      AND status = 'active'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: duplicate active timers were not all stopped';
  END IF;
  IF v_duration <= 0 THEN
    RAISE EXCEPTION 'TEST FAIL: stop timer did not return a positive duration';
  END IF;
  RAISE NOTICE 'PASS: duplicate legacy active timers stop safely';
END
$duplicate_active_timers$;
RESET ROLE;


-- A branch integration must not leave duplicate PostgREST overloads whose
-- argument names match but whose parameter order differs.
DO $rpc_overload_contract$
DECLARE
  v_start_count INTEGER;
  v_manual_count INTEGER;
  v_start_order_count INTEGER;
  v_manual_order_count INTEGER;
BEGIN
  SELECT count(*) INTO v_start_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'start_time_tracking'
    AND ARRAY(
      SELECT argument_name
      FROM unnest(p.proargnames) AS argument_name
      ORDER BY argument_name
    ) = ARRAY['p_business_id','p_description','p_project_id','p_tags','p_task_id']::TEXT[];

  SELECT count(*) INTO v_manual_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'add_manual_time_entry'
    AND ARRAY(
      SELECT argument_name
      FROM unnest(p.proargnames) AS argument_name
      ORDER BY argument_name
    ) = ARRAY['p_billable','p_business_id','p_description','p_end_time','p_start_time','p_tags']::TEXT[];

  SELECT count(*) INTO v_start_order_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'start_time_tracking'
    AND p.proargnames = ARRAY['p_description','p_task_id','p_project_id','p_tags','p_business_id']::TEXT[];

  SELECT count(*) INTO v_manual_order_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'add_manual_time_entry'
    AND p.proargnames = ARRAY['p_description','p_start_time','p_end_time','p_billable','p_tags','p_business_id']::TEXT[];

  IF v_start_count <> 1 OR v_manual_count <> 1
     OR v_start_order_count <> 1 OR v_manual_order_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: PostgREST timer RPC argument-name overloads are ambiguous (start %, manual %)',
      v_start_count, v_manual_count;
  END IF;
  RAISE NOTICE 'PASS: timer RPC names resolve to exactly one overload each';
END
$rpc_overload_contract$;



-- Legacy no-business-argument read RPCs expose a caller's records across all
-- workspaces; the page now uses explicit business/staff filters.
DO $legacy_time_read_rpc$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND ((p.proname = 'get_active_time_entry' AND p.pronargs = 0)
        OR (p.proname = 'get_time_entries_range' AND p.pronargs = 2))
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: cross-workspace legacy time read RPC remains exposed';
  END IF;
  RAISE NOTICE 'PASS: legacy cross-workspace time read RPCs are retired';
END
$legacy_time_read_rpc$;


-- Time-off RPCs must bind every request and decision to the explicit active
-- workspace; the old auth.uid()-only overloads are not retained.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  json_build_object('sub','77777777-7777-7777-7777-777777777702','role','authenticated')::TEXT,FALSE);
SELECT public.request_time_off(
  'vacation', CURRENT_DATE + 30, CURRENT_DATE + 31,
  'Workspace-scoped leave request',
  '77777777-0000-0000-0000-000000000001'
);

DO $time_off_cross_tenant$
BEGIN
  BEGIN
    PERFORM public.request_time_off(
      'vacation', CURRENT_DATE + 40, CURRENT_DATE + 41,
      'Wrong workspace request',
      '77777777-0000-0000-0000-000000000002'
    );
    RAISE EXCEPTION 'TEST FAIL: employee requested leave in another business';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business leave request denied';
  END;
END
$time_off_cross_tenant$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  json_build_object('sub','77777777-7777-7777-7777-777777777703','role','authenticated')::TEXT,FALSE);
SELECT public.approve_time_off(
  (SELECT id FROM public.time_off_requests
   WHERE staff_id = '77777777-0000-0000-0000-000000000102'
     AND start_date = CURRENT_DATE + 30),
  '77777777-0000-0000-0000-000000000001'
);

DO $time_off_approved$
BEGIN
  IF (SELECT status FROM public.time_off_requests
      WHERE staff_id = '77777777-0000-0000-0000-000000000102'
        AND start_date = CURRENT_DATE + 30) <> 'approved' THEN
    RAISE EXCEPTION 'TEST FAIL: authorized workspace manager could not approve leave';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND ((p.proname = 'request_time_off' AND p.pronargs = 4)
        OR (p.proname = 'approve_time_off' AND p.pronargs = 1)
        OR (p.proname = 'deny_time_off' AND p.pronargs = 2))
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: unscoped legacy time-off RPC overload remains';
  END IF;
  RAISE NOTICE 'PASS: time-off request and approval are workspace-scoped';
END
$time_off_approved$;
RESET ROLE;


-- A workspace owner may manage other employees' leave, but cannot approve or
-- deny their own request.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  json_build_object('sub','77777777-7777-7777-7777-777777777701','role','authenticated')::TEXT,FALSE);
SELECT public.request_time_off(
  'vacation', CURRENT_DATE + 50, CURRENT_DATE + 51,
  'Owner self-decision regression',
  '77777777-0000-0000-0000-000000000001'
);
DO $time_off_self_decision$
DECLARE
  v_request_id UUID;
  v_blocked BOOLEAN;
BEGIN
  SELECT id INTO v_request_id
  FROM public.time_off_requests
  WHERE staff_id = '77777777-0000-0000-0000-000000000101'
    AND start_date = CURRENT_DATE + 50;

  v_blocked := FALSE;
  BEGIN
    PERFORM public.approve_time_off(v_request_id, '77777777-0000-0000-0000-000000000001');
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'TEST FAIL: owner approved their own leave request';
  END IF;

  v_blocked := FALSE;
  BEGIN
    PERFORM public.deny_time_off(v_request_id, 'Self-denial must be blocked',
      '77777777-0000-0000-0000-000000000001');
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  IF NOT v_blocked OR (SELECT status FROM public.time_off_requests WHERE id = v_request_id) <> 'pending' THEN
    RAISE EXCEPTION 'TEST FAIL: owner denied their own leave request';
  END IF;
  RAISE NOTICE 'PASS: leave requester cannot approve or deny their own request';
END
$time_off_self_decision$;
RESET ROLE;

ROLLBACK;
