-- Atomic approval decision authorization regression.
-- All fixtures are synthetic and rolled back. Calls execute as authenticated.

BEGIN;

DO $fixtures$
DECLARE
  trigger_row record;
BEGIN
  ALTER TABLE public.staff DISABLE TRIGGER staff_automation_trigger;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;

  INSERT INTO public.organizations(id,name)
  VALUES ('e8000000-0000-8000-8000-000000000001','Approval Decision Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses(id,name,organization_id)
  VALUES
    ('e8000000-0000-8000-8000-000000000002','Approval Decision A','e8000000-0000-8000-8000-000000000001'),
    ('e8000000-0000-8000-8000-000000000003','Approval Decision B','e8000000-0000-8000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users(id,email) VALUES
    ('e8000000-0000-8000-8000-000000000004','decision-actor@probe.test'),
    ('e8000000-0000-8000-8000-000000000005','decision-target@probe.test'),
    ('e8000000-0000-8000-8000-000000000006','decision-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff(id,business_id,user_id,name,full_name,email,role,member_kind,active,is_active)
  VALUES
    -- Actor is ordinary staff in A but an authorized manager in B.
    ('e8000000-0000-8000-8000-000000000007','e8000000-0000-8000-8000-000000000002',
     'e8000000-0000-8000-8000-000000000004','Actor A','Actor A','decision.actor.a@probe.test','staff','staff',true,true),
    ('e8000000-0000-8000-8000-000000000008','e8000000-0000-8000-8000-000000000003',
     'e8000000-0000-8000-8000-000000000004','Actor B','Actor B','decision.actor.b@probe.test','manager','staff',true,true),
    ('e8000000-0000-8000-8000-000000000009','e8000000-0000-8000-8000-000000000003',
     'e8000000-0000-8000-8000-000000000005','Target B','Target B','decision.target.b@probe.test','staff','staff',true,true),
    ('e8000000-0000-8000-8000-000000000010','e8000000-0000-8000-8000-000000000002',
     'e8000000-0000-8000-8000-000000000006','Foreign A','Foreign A','decision.foreign.a@probe.test','manager','staff',true,true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.authority_graph(
    business_id,staff_id,entity_type,authority_type,approval_limit,is_active
  )
  VALUES
    ('e8000000-0000-8000-8000-000000000003','e8000000-0000-8000-8000-000000000008','expense','approve',10000,true),
    ('e8000000-0000-8000-8000-000000000002','e8000000-0000-8000-8000-000000000010','expense','approve',10000,true)
  ON CONFLICT DO NOTHING;

  INSERT INTO public.approvals(
    id,business_id,entity_type,entity_id,requester_id,current_step,total_steps,status,amount,description
  )
  VALUES
    ('e8000000-0000-8000-8000-000000000020','e8000000-0000-8000-8000-000000000003','expense',
     'e8000000-0000-8000-8000-000000000030','e8000000-0000-8000-8000-000000000009',1,2,'pending',500,'Two-step approval'),
    ('e8000000-0000-8000-8000-000000000021','e8000000-0000-8000-8000-000000000003','expense',
     'e8000000-0000-8000-8000-000000000031','e8000000-0000-8000-8000-000000000009',1,2,'pending',500,'Rejected approval'),
    ('e8000000-0000-8000-8000-000000000022','e8000000-0000-8000-8000-000000000003','expense',
     'e8000000-0000-8000-8000-000000000032','e8000000-0000-8000-8000-000000000009',1,1,'pending',500,'Cross-tenant attempt')
  ON CONFLICT (id) DO NOTHING;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
  ALTER TABLE public.staff ENABLE TRIGGER staff_automation_trigger;
END
$fixtures$;

-- Contract: low-level enforcement is not a client RPC; only the atomic,
-- caller-bound decision endpoint is executable by authenticated users.
DO $grants$
BEGIN
  IF has_function_privilege('authenticated',
       'public.enforce_approval(uuid,uuid,text,uuid,numeric,boolean)','EXECUTE')
     OR has_function_privilege('anon',
       'public.enforce_approval(uuid,uuid,text,uuid,numeric,boolean)','EXECUTE')
     OR NOT has_function_privilege('authenticated',
       'public.process_approval_decision(uuid,text,text)','EXECUTE')
     OR has_function_privilege('anon',
       'public.process_approval_decision(uuid,text,text)','EXECUTE')
     OR has_table_privilege('authenticated','public.approval_requests','UPDATE')
     OR has_table_privilege('authenticated','public.approvals','UPDATE')
     OR has_table_privilege('authenticated','public.approval_actions','INSERT') THEN
    RAISE EXCEPTION 'TEST FAIL: approval RPC or compatibility-view grants violate the caller-bound contract';
  END IF;
END
$grants$;

SET LOCAL ROLE authenticated;

DO $positive$
DECLARE
  v_result jsonb;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub','e8000000-0000-8000-8000-000000000004','role','authenticated')::text,
    false
  );

  SELECT count(*) INTO v_visible_count
  FROM public.approval_requests
  WHERE id = 'e8000000-0000-8000-8000-000000000020';
  IF v_visible_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: configured approver cannot see the pending approval in the invoker-rights view';
  END IF;

  v_result := public.process_approval_decision(
    'e8000000-0000-8000-8000-000000000020','approve','first approval step'
  );
  IF v_result->>'status' IS DISTINCT FROM 'pending'
     OR (v_result->>'current_level')::integer IS DISTINCT FROM 2 THEN
    RAISE EXCEPTION 'TEST FAIL: first approval did not advance to the next pending step';
  END IF;

  v_result := public.process_approval_decision(
    'e8000000-0000-8000-8000-000000000020','approve','final approval step'
  );
  IF v_result->>'status' IS DISTINCT FROM 'approved'
     OR (v_result->>'current_level')::integer IS DISTINCT FROM 3 THEN
    RAISE EXCEPTION 'TEST FAIL: final approval did not complete the configured two-step chain';
  END IF;

  BEGIN
    PERFORM public.process_approval_decision(
      'e8000000-0000-8000-8000-000000000020','approve','duplicate approval'
    );
    RAISE EXCEPTION 'TEST FAIL: already-approved request accepted a second decision';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    RAISE NOTICE 'PASS: duplicate approval decision is rejected';
  END;

  RAISE NOTICE 'PASS: multi-business manager can approve in the target business and the chain advances atomically';
END
$positive$;

DO $rejection$
DECLARE
  v_result jsonb;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub','e8000000-0000-8000-8000-000000000004','role','authenticated')::text,
    false
  );
  v_result := public.process_approval_decision(
    'e8000000-0000-8000-8000-000000000021','reject','not approved'
  );
  IF v_result->>'status' IS DISTINCT FROM 'rejected' THEN
    RAISE EXCEPTION 'TEST FAIL: rejection did not persist through the atomic decision RPC';
  END IF;
  RAISE NOTICE 'PASS: authorized rejection is recorded atomically';
END
$rejection$;

DO $cross_tenant$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub','e8000000-0000-8000-8000-000000000006','role','authenticated')::text,
    false
  );
  IF EXISTS (
    SELECT 1 FROM public.approval_requests
    WHERE id = 'e8000000-0000-8000-8000-000000000022'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: foreign actor can see another business approval';
  END IF;
  BEGIN
    PERFORM public.process_approval_decision(
      'e8000000-0000-8000-8000-000000000022','approve','foreign business attempt'
    );
    RAISE EXCEPTION 'TEST FAIL: actor without target-business membership approved a request';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: cross-business approval is denied';
  END;
END
$cross_tenant$;

RESET ROLE;

DO $readback$
DECLARE
  v_status text;
  v_step integer;
  v_actions integer;
BEGIN
  SELECT status,current_step INTO v_status,v_step
  FROM public.approvals WHERE id='e8000000-0000-8000-8000-000000000020';
  SELECT count(*) INTO v_actions FROM public.approval_actions
  WHERE approval_id='e8000000-0000-8000-8000-000000000020';
  IF v_status IS DISTINCT FROM 'approved' OR v_step IS DISTINCT FROM 3 OR v_actions <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: approval state and action audit are not transactionally consistent';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.approval_actions
    WHERE approval_id='e8000000-0000-8000-8000-000000000022'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: denied cross-business decision left an action row';
  END IF;
  RAISE NOTICE 'PASS: approval action log and state transition remain consistent';
END
$readback$;

ROLLBACK;
