-- Time-off request self-service and approval authorization regression.
DO $verify$
DECLARE
  v_count integer;
  v_bad text;
  v_name text;
  v_signature text;
  v_definition text;
  v_config text[];
  v_public_execute boolean;
BEGIN
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.time_off_requests'::regclass) THEN
    RAISE EXCEPTION 'FAIL: RLS disabled on time_off_requests';
  END IF;
  SELECT count(*) INTO v_count FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'time_off_requests'
    AND policyname IN ('time_off_requests_self_select', 'time_off_requests_management_select');
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'FAIL: expected two time-off read policies, found %', v_count;
  END IF;
  SELECT string_agg(policyname || ' (' || cmd || ')', ', ') INTO v_bad
  FROM pg_policies
  WHERE schemaname = 'public' AND tablename = 'time_off_requests' AND cmd = 'ALL';
  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: broad time-off policy remains: %', v_bad;
  END IF;

  IF has_table_privilege('anon', 'public.time_off_requests', 'SELECT')
     OR has_table_privilege('anon', 'public.time_off_requests', 'INSERT')
     OR has_table_privilege('anon', 'public.time_off_requests', 'UPDATE')
     OR has_table_privilege('anon', 'public.time_off_requests', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: anon retains time-off table privileges';
  END IF;
  IF has_table_privilege('authenticated', 'public.time_off_requests', 'INSERT')
     OR has_table_privilege('authenticated', 'public.time_off_requests', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.time_off_requests', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: browser clients retain direct time-off mutations';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.time_off_requests', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost time-off request reads';
  END IF;

  FOR v_name, v_signature IN
    SELECT * FROM (VALUES
      ('request_time_off', 'public.request_time_off(text,date,date,text)'),
      ('approve_time_off', 'public.approve_time_off(uuid)'),
      ('deny_time_off', 'public.deny_time_off(uuid,text)'),
      ('decide_timesheet', 'public.decide_timesheet(uuid,text,uuid,text)')
    ) AS f(name, signature)
  LOOP
    IF has_function_privilege('anon', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: anon can execute %', v_name;
    END IF;
    IF NOT has_function_privilege('authenticated', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: authenticated lost %', v_name;
    END IF;
    SELECT EXISTS (
      SELECT 1 FROM pg_proc p, LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
      WHERE p.oid = v_signature::regprocedure
        AND a.grantee = 0 AND a.privilege_type = 'EXECUTE'
    ) INTO v_public_execute;
    IF v_public_execute THEN
      RAISE EXCEPTION 'FAIL: PUBLIC can execute %', v_name;
    END IF;
    SELECT pg_get_functiondef(p.oid), p.proconfig
    INTO v_definition, v_config
    FROM pg_proc p WHERE p.oid = v_signature::regprocedure;
    IF position('auth.uid()' IN v_definition) = 0
       OR NOT (COALESCE(v_config, '{}'::text[]) @> ARRAY['search_path=pg_catalog, public, pg_temp']) THEN
      RAISE EXCEPTION 'FAIL: % lacks caller guard or pinned search_path', v_name;
    END IF;
  END LOOP;

  IF position('v_request.staff_id = v_staff.id' IN pg_get_functiondef('public.approve_time_off(uuid)'::regprocedure)) = 0
     OR position('v_request.staff_id = v_staff.id' IN pg_get_functiondef('public.deny_time_off(uuid,text)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'FAIL: time-off self-approval protection missing';
  END IF;

  RAISE NOTICE 'PASS: time-off reads are scoped and all writes use guarded authenticated RPCs';
END
$verify$;


-- Behavioral regression: request is self-scoped; only another employee's
-- request in the manager's own business can be approved or denied.
DO $behavior$
DECLARE
  v_a_business UUID := '11111111-1111-1111-1111-111111111151';
  v_b_business UUID := '22222222-2222-2222-2222-222222222252';
  v_a_org UUID := '33333333-3333-3333-3333-333333333353';
  v_b_org UUID := '44444444-4444-4444-4444-444444444454';
  v_a_user UUID := 'aaaaaaaa-0000-0000-0000-000000000151';
  v_b_user UUID := 'bbbbbbbb-0000-0000-0000-000000000252';
  v_mgr_user UUID := 'cccccccc-0000-0000-0000-000000000353';
  v_a_staff UUID := 'aaaa0000-0000-0000-0000-000000000151';
  v_b_staff UUID := 'bbbb0000-0000-0000-0000-000000000252';
  v_mgr UUID := 'cccc0000-0000-0000-0000-000000000353';
  v_request UUID;
  v_denial UUID;
  v_blocked BOOLEAN;
  v_status TEXT;
  v_approver UUID;
BEGIN
  DELETE FROM public.time_off_requests WHERE id IN (v_request, v_denial);
  DELETE FROM public.staff WHERE id IN (v_a_staff, v_b_staff, v_mgr);
  DELETE FROM public.businesses WHERE id IN (v_a_business, v_b_business);
  DELETE FROM auth.users WHERE id IN (v_a_user, v_b_user, v_mgr_user);
  DELETE FROM public.organizations WHERE id IN (v_a_org, v_b_org);

  INSERT INTO public.organizations (id, name)
    VALUES (v_a_org, 'Time Off Guard A'), (v_b_org, 'Time Off Guard B');
  INSERT INTO public.businesses (id, name, organization_id)
    VALUES (v_a_business, 'Time Off Tenant A', v_a_org),
           (v_b_business, 'Time Off Tenant B', v_b_org);
  INSERT INTO auth.users (id, email)
    VALUES (v_a_user, 'timeoff-a@test.invalid'),
           (v_b_user, 'timeoff-b@test.invalid'),
           (v_mgr_user, 'timeoff-manager@test.invalid');
  INSERT INTO public.staff (id, business_id, user_id, email, name, role, active)
    VALUES (v_a_staff, v_a_business, v_a_user, 'timeoff-a@test.invalid', 'Tenant A Owner', 'owner', true),
           (v_b_staff, v_b_business, v_b_user, 'timeoff-b@test.invalid', 'Tenant B Employee', 'staff', true),
           (v_mgr, v_b_business, v_mgr_user, 'timeoff-manager@test.invalid', 'Tenant B Manager', 'manager', true);

  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_request := public.request_time_off('vacation', CURRENT_DATE + 7, CURRENT_DATE + 9, 'annual leave');
  RESET ROLE;

  IF NOT EXISTS (
    SELECT 1 FROM public.time_off_requests r
    WHERE r.id = v_request AND r.staff_id = v_b_staff AND r.business_id = v_b_business
      AND r.status = 'pending'
  ) THEN
    RAISE EXCEPTION 'FAIL: request_time_off did not create a self-owned pending request';
  END IF;

  -- Requester cannot approve their own request.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.approve_time_off(v_request);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN RAISE EXCEPTION 'FAIL: requester approved their own leave'; END IF;

  -- A different tenant's owner cannot approve the request.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_a_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.approve_time_off(v_request);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN RAISE EXCEPTION 'FAIL: cross-tenant leave approval succeeded'; END IF;

  -- Same-business manager can approve, with their own identity recorded.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_mgr_user)::text, false);
  SET LOCAL ROLE authenticated;
  PERFORM public.approve_time_off(v_request);
  RESET ROLE;
  SELECT status, approved_by INTO v_status, v_approver
  FROM public.time_off_requests WHERE id = v_request;
  IF v_status <> 'approved' OR v_approver <> v_mgr THEN
    RAISE EXCEPTION 'FAIL: manager approval did not persist with caller identity';
  END IF;

  -- A second request exercises the denial path and reason/audit attribution.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_user)::text, false);
  SET LOCAL ROLE authenticated;
  v_denial := public.request_time_off('personal', CURRENT_DATE + 14, CURRENT_DATE + 14, 'appointment');
  RESET ROLE;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_mgr_user)::text, false);
  SET LOCAL ROLE authenticated;
  PERFORM public.deny_time_off(v_denial, 'Please select another date.');
  RESET ROLE;
  SELECT status, approved_by INTO v_status, v_approver
  FROM public.time_off_requests WHERE id = v_denial;
  IF v_status <> 'denied' OR v_approver <> v_mgr THEN
    RAISE EXCEPTION 'FAIL: manager denial did not persist with caller identity';
  END IF;
  IF (SELECT denial_reason FROM public.time_off_requests WHERE id = v_denial) <> 'Please select another date.' THEN
    RAISE EXCEPTION 'FAIL: denial reason was not persisted';
  END IF;

  DELETE FROM public.time_off_requests WHERE id IN (v_request, v_denial);
  DELETE FROM public.staff WHERE id IN (v_a_staff, v_b_staff, v_mgr);
  DELETE FROM public.businesses WHERE id IN (v_a_business, v_b_business);
  DELETE FROM auth.users WHERE id IN (v_a_user, v_b_user, v_mgr_user);
  DELETE FROM public.organizations WHERE id IN (v_a_org, v_b_org);
  RAISE NOTICE 'PASS: time-off self-service and manager decisions are tenant-scoped';
END
$behavior$;
