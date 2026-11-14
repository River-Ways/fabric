-- Sarah action SQL actor resolution must match the shared active-business contract.
BEGIN;

DO $fixture$
DECLARE
  t record;
BEGIN
  FOR t IN
    SELECT tgname FROM pg_trigger
     WHERE tgrelid = 'public.businesses'::regclass
       AND NOT tgisinternal
       AND tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', t.tgname);
  END LOOP;

  INSERT INTO public.organizations (id, name)
  VALUES ('eb000000-0000-7000-8000-000000000001', 'Sarah Membership Contract Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES ('eb000000-0000-7000-8000-000000000002', 'Sarah Membership Contract Business', 'eb000000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('eb000000-0000-7000-8000-000000000003', 'sarah-null-flags@probe.test'),
    ('eb000000-0000-7000-8000-000000000004', 'sarah-inactive@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    ('eb000000-0000-7000-8000-000000000005', 'eb000000-0000-7000-8000-000000000002',
     'eb000000-0000-7000-8000-000000000003', 'Sarah Null Flags', 'Sarah Null Flags', 'sarah.null@probe.test', 'manager', 'staff', NULL, NULL),
    ('eb000000-0000-7000-8000-000000000006', 'eb000000-0000-7000-8000-000000000002',
     'eb000000-0000-7000-8000-000000000004', 'Sarah Inactive', 'Sarah Inactive', 'sarah.inactive@probe.test', 'manager', 'staff', false, false)
  ON CONFLICT (id) DO NOTHING;

  FOR t IN
    SELECT tgname FROM pg_trigger
     WHERE tgrelid = 'public.businesses'::regclass
       AND NOT tgisinternal
       AND tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', t.tgname);
  END LOOP;
END
$fixture$;

DO $contract$
DECLARE
  v_id uuid;
BEGIN
  IF to_regprocedure('public.resolve_sarah_actor_staff(uuid)') IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: Sarah actor resolver is missing';
  END IF;
  IF has_function_privilege('authenticated', 'public.resolve_sarah_actor_staff(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.resolve_sarah_actor_staff(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: internal Sarah actor resolver is externally executable';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.claim_sarah_action(uuid,jsonb)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.complete_sarah_action(uuid,text,jsonb,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated Sarah action lifecycle grants were not preserved';
  END IF;

  IF position('resolve_sarah_actor_staff' IN pg_get_functiondef('public.create_sarah_action_run(uuid,text,text,text,jsonb,text,boolean)'::regprocedure)) = 0
     OR position('resolve_sarah_actor_staff' IN pg_get_functiondef('public.approve_sarah_action(uuid)'::regprocedure)) = 0
     OR position('resolve_sarah_actor_staff' IN pg_get_functiondef('public.reject_sarah_action(uuid,text)'::regprocedure)) = 0
     OR position('resolve_sarah_actor_staff' IN pg_get_functiondef('public.claim_sarah_action(uuid,jsonb)'::regprocedure)) = 0
     OR position('resolve_sarah_actor_staff' IN pg_get_functiondef('public.complete_sarah_action(uuid,text,jsonb,text)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: a Sarah action lifecycle RPC still uses the legacy membership lookup';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'eb000000-0000-7000-8000-000000000003', 'role', 'authenticated')::text,
    false
  );

  SELECT id INTO v_id
    FROM public.resolve_sarah_actor_staff('eb000000-0000-7000-8000-000000000002');
  IF v_id <> 'eb000000-0000-7000-8000-000000000005' THEN
    RAISE EXCEPTION 'TEST FAIL: nullable active flags were not treated consistently as active';
  END IF;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES ('eb000000-0000-7000-8000-000000000007', 'eb000000-0000-7000-8000-000000000002',
          'eb000000-0000-7000-8000-000000000003', 'Sarah Duplicate', 'Sarah Duplicate',
          'sarah.duplicate@probe.test', 'manager', 'staff', true, true);

  BEGIN
    PERFORM * FROM public.resolve_sarah_actor_staff('eb000000-0000-7000-8000-000000000002');
    RAISE EXCEPTION 'TEST FAIL: duplicate active Sarah memberships were accepted' USING ERRCODE='P0001';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: duplicate active memberships fail closed';
  END;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'eb000000-0000-7000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );
  BEGIN
    PERFORM * FROM public.resolve_sarah_actor_staff('eb000000-0000-7000-8000-000000000002');
    RAISE EXCEPTION 'TEST FAIL: explicitly inactive Sarah membership was accepted' USING ERRCODE='P0001';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: explicitly inactive memberships are rejected';
  END;
END
$contract$;

DO $policy$
DECLARE
  v_runs text;
  v_approvals text;
BEGIN
  SELECT qual INTO v_runs FROM pg_policies
   WHERE schemaname='public' AND tablename='sarah_action_runs' AND policyname='sarah_action_runs_read';
  SELECT qual INTO v_approvals FROM pg_policies
   WHERE schemaname='public' AND tablename='sarah_action_approvals' AND policyname='sarah_action_approvals_read';
  IF v_runs IS NULL OR v_approvals IS NULL
     OR lower(v_runs) NOT LIKE '%coalesce%' OR lower(v_approvals) NOT LIKE '%coalesce%' THEN
    RAISE EXCEPTION 'TEST FAIL: Sarah read policies do not use the nullable active-flag contract';
  END IF;
END
$policy$;

ROLLBACK;
