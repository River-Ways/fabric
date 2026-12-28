-- Universal business activity lifecycle contract: tenant isolation,
-- state transitions, direct-table write lockdown and task-event bridge.
BEGIN;

DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='businesses'
      AND NOT t.tgisinternal AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I',trigger_row.tgname);
  END LOOP;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='tasks'
      AND NOT t.tgisinternal AND t.tgname <> 'trg_task_activity_lifecycle'
  LOOP
    EXECUTE format('ALTER TABLE public.tasks DISABLE TRIGGER %I',trigger_row.tgname);
  END LOOP;

  INSERT INTO auth.users(id,email) VALUES
    ('11111111-1111-4111-8111-111111111111','lifecycle-a@example.invalid'),
    ('22222222-2222-4222-8222-222222222222','lifecycle-b@example.invalid')
  ON CONFLICT(id) DO NOTHING;

  INSERT INTO public.organizations(id,name) VALUES
    ('aaa00000-0000-4000-8000-000000000011','Lifecycle Org A'),
    ('bbb00000-0000-4000-8000-000000000022','Lifecycle Org B')
  ON CONFLICT(id) DO NOTHING;

  INSERT INTO public.businesses(id,name,organization_id) VALUES
    ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11','Lifecycle Business A','aaa00000-0000-4000-8000-000000000011'),
    ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb22','Lifecycle Business B','bbb00000-0000-4000-8000-000000000022')
  ON CONFLICT(id) DO NOTHING;

  INSERT INTO public.staff(id,business_id,user_id,name,email,role,member_kind) VALUES
    ('aa000000-0000-4000-8000-000000000011','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11','11111111-1111-4111-8111-111111111111','Lifecycle Owner A','lifecycle-a@example.invalid','owner','owner'),
    ('bb000000-0000-4000-8000-000000000022','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb22','22222222-2222-4222-8222-222222222222','Lifecycle Owner B','lifecycle-b@example.invalid','owner','owner')
  ON CONFLICT(id) DO NOTHING;

  INSERT INTO public.tasks(id,business_id,title,status,created_by,assignee_id) VALUES
    ('7a5c0001-0000-4000-8000-000000000011','aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11','Lifecycle task A','in_progress','aa000000-0000-4000-8000-000000000011','aa000000-0000-4000-8000-000000000011'),
    ('7a5c0002-0000-4000-8000-000000000022','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb22','Lifecycle task B','in_progress','bb000000-0000-4000-8000-000000000022','bb000000-0000-4000-8000-000000000022')
  ON CONFLICT(id) DO NOTHING;

  UPDATE public.tasks SET status='done'
  WHERE id='7a5c0001-0000-4000-8000-000000000011';

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='tasks'
      AND NOT t.tgisinternal AND t.tgname <> 'trg_task_activity_lifecycle'
  LOOP
    EXECUTE format('ALTER TABLE public.tasks ENABLE TRIGGER %I',trigger_row.tgname);
  END LOOP;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='businesses'
      AND NOT t.tgisinternal AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I',trigger_row.tgname);
  END LOOP;
END
$fixture$;

-- The event bridge must create and close the task lifecycle.
DO $bridge$
DECLARE
  v_state text;
  v_closed timestamptz;
BEGIN
  SELECT state,closed_at INTO v_state,v_closed
  FROM public.business_activity_lifecycles
  WHERE business_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11'
    AND entity_type='task'
    AND entity_id='7a5c0001-0000-4000-8000-000000000011'
    AND lifecycle_type='task';
  IF v_state IS DISTINCT FROM 'closed' OR v_closed IS NULL THEN
    RAISE EXCEPTION 'task lifecycle bridge did not close completed task';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_attendance_activity_lifecycle' AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_time_entry_activity_lifecycle' AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_meeting_activity_lifecycle' AND NOT tgisinternal)
     OR NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='trg_task_activity_lifecycle' AND NOT tgisinternal) THEN
    RAISE EXCEPTION 'one or more operational event lifecycle bridges are missing';
  END IF;
END
$bridge$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  json_build_object('sub','11111111-1111-4111-8111-111111111111','role','authenticated')::text,
  false);

DO $test$
DECLARE
  v_manual uuid;
  v_blocked boolean := false;
  v_count integer;
  v_state text;
  v_closed timestamptz;
BEGIN
  RAISE NOTICE 'lifecycle ACL diagnostics: owner=%, relacl=%, auth_super=%, auth_insert=%, auth_update=%, anon_select=%, auth_member_postgres=%',
    (SELECT pg_get_userbyid(relowner) FROM pg_class WHERE oid='public.business_activity_lifecycles'::regclass),
    (SELECT relacl::text FROM pg_class WHERE oid='public.business_activity_lifecycles'::regclass),
    (SELECT rolsuper FROM pg_roles WHERE rolname='authenticated'),
    has_table_privilege('authenticated','public.business_activity_lifecycles','INSERT'),
    has_table_privilege('authenticated','public.business_activity_lifecycles','UPDATE'),
    has_table_privilege('anon','public.business_activity_lifecycles','SELECT'),
    pg_has_role('authenticated','postgres','MEMBER');
  IF has_table_privilege('authenticated','public.business_activity_lifecycles','INSERT') THEN
    RAISE EXCEPTION 'authenticated can directly INSERT lifecycle rows';
  END IF;
  IF has_table_privilege('authenticated','public.business_activity_lifecycles','UPDATE') THEN
    RAISE EXCEPTION 'authenticated can directly UPDATE lifecycle rows';
  END IF;
  IF has_table_privilege('authenticated','public.business_activity_intervals','INSERT') THEN
    RAISE EXCEPTION 'authenticated can directly INSERT lifecycle intervals';
  END IF;
  IF has_table_privilege('authenticated','public.business_activity_intervals','UPDATE') THEN
    RAISE EXCEPTION 'authenticated can directly UPDATE lifecycle intervals';
  END IF;
  IF has_table_privilege('authenticated','public.business_activity_lifecycles','DELETE') THEN
    RAISE EXCEPTION 'authenticated can directly DELETE lifecycle rows';
  END IF;
  IF has_table_privilege('authenticated','public.business_activity_intervals','DELETE') THEN
    RAISE EXCEPTION 'authenticated can directly DELETE lifecycle intervals';
  END IF;
  IF has_table_privilege('authenticated','public.business_activity_intervals','UPDATE') THEN
    RAISE EXCEPTION 'authenticated can directly UPDATE lifecycle intervals';
  END IF;
  IF NOT has_table_privilege('authenticated','public.business_activity_lifecycles','SELECT')
     OR NOT has_table_privilege('authenticated','public.business_activity_intervals','SELECT') THEN
    RAISE EXCEPTION 'authenticated tenant-scoped lifecycle SELECT access was unexpectedly removed';
  END IF;
  IF has_table_privilege('anon','public.business_activity_lifecycles','SELECT') THEN
    RAISE EXCEPTION 'anon can directly SELECT lifecycle rows';
  END IF;
  IF has_table_privilege('anon','public.business_activity_intervals','SELECT') THEN
    RAISE EXCEPTION 'anon can directly SELECT lifecycle intervals';
  END IF;

  IF NOT has_function_privilege('authenticated','public.open_business_activity(uuid,text,uuid,text,jsonb)','EXECUTE')
     OR has_function_privilege('anon','public.open_business_activity(uuid,text,uuid,text,jsonb)','EXECUTE') THEN
    RAISE EXCEPTION 'lifecycle RPC execute grants are not least-privilege';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.business_activity_lifecycles
  WHERE business_id='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb22';
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'cross-tenant lifecycle rows are visible';
  END IF;

  BEGIN
    PERFORM public.open_business_activity(
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb22',
      'test','00000000-0000-4000-8000-000000000099','cross_tenant','{}'::jsonb
    );
  EXCEPTION WHEN OTHERS THEN
    v_blocked := true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'cross-business lifecycle open was not rejected'; END IF;

  v_blocked := false;
  BEGIN
    INSERT INTO public.business_activity_lifecycles(
      business_id,actor_staff_id,entity_type,lifecycle_type,state
    ) VALUES (
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11',
      'aa000000-0000-4000-8000-000000000011',
      'direct_write_test','direct_write_test','active'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_blocked := true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'authenticated direct lifecycle table write unexpectedly succeeded'; END IF;

  v_manual := public.open_business_activity(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11',
    'manual_test','00000000-0000-4000-8000-000000000098',
    'manual_test','{"source":"ci_contract"}'::jsonb
  );

  v_blocked := false;
  BEGIN
    PERFORM public.open_business_activity(
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11',
      'manual_test','00000000-0000-4000-8000-000000000097',
      'manual_test','{}'::jsonb
    );
  EXCEPTION WHEN OTHERS THEN
    v_blocked := true;
  END;
  IF NOT v_blocked THEN RAISE EXCEPTION 'duplicate open lifecycle was not rejected'; END IF;

  PERFORM public.pause_business_activity(v_manual,'planned break');
  PERFORM public.resume_business_activity(v_manual);
  PERFORM public.close_business_activity(v_manual,'{"result":"closed"}'::jsonb);

  SELECT state,closed_at INTO v_state,v_closed
  FROM public.business_activity_lifecycles WHERE id=v_manual;
  IF v_state IS DISTINCT FROM 'closed' OR v_closed IS NULL THEN
    RAISE EXCEPTION 'manual lifecycle did not complete its close transition';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.business_activity_intervals
  WHERE lifecycle_id=v_manual AND ended_at IS NOT NULL;
  IF v_count <> 3 THEN
    RAISE EXCEPTION 'expected three closed active/break/active intervals; found %',v_count;
  END IF;
END
$test$;

RESET ROLE;
ROLLBACK;
