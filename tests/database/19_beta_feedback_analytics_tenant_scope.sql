-- Regression: beta feedback and analytics events must be tenant-bound.
-- Run after the complete migration chain with a privileged database test role.

BEGIN;

DO $seed$
DECLARE v_trigger record;
BEGIN
  FOR v_trigger IN
    SELECT t.tgname FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='businesses' AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I',v_trigger.tgname);
  END LOOP;

  INSERT INTO auth.users(id,email) VALUES
    ('99111111-1111-1111-1111-111111111111','godmode-owner-a@test.invalid'),
    ('99222222-2222-2222-2222-222222222222','godmode-owner-b@test.invalid')
  ON CONFLICT(id) DO NOTHING;
  INSERT INTO public.organizations(id,name) VALUES
    ('99333333-3333-3333-3333-333333333333','Godmode Org A'),
    ('99444444-4444-4444-4444-444444444444','Godmode Org B')
  ON CONFLICT(id) DO NOTHING;
  INSERT INTO public.businesses(id,name,organization_id) VALUES
    ('99555555-5555-5555-5555-555555555555','Godmode Business A','99333333-3333-3333-3333-333333333333'),
    ('99666666-6666-6666-6666-666666666666','Godmode Business B','99444444-4444-4444-4444-444444444444')
  ON CONFLICT(id) DO NOTHING;
  INSERT INTO public.staff(id,business_id,user_id,name,email,role,member_kind) VALUES
    ('99777777-7777-7777-7777-777777777777','99555555-5555-5555-5555-555555555555','99111111-1111-1111-1111-111111111111','Godmode Owner A','godmode-owner-a@test.invalid','owner','owner'),
    ('99888888-8888-8888-8888-888888888888','99666666-6666-6666-6666-666666666666','99222222-2222-2222-2222-222222222222','Godmode Owner B','godmode-owner-b@test.invalid','owner','owner')
  ON CONFLICT(id) DO NOTHING;
  INSERT INTO public.beta_feedback(id,business_id,staff_id,route,description,user_agent,console_errors,app_version) VALUES
    ('99990000-0000-0000-0000-000000000001','99555555-5555-5555-5555-555555555555','99777777-7777-7777-7777-777777777777','/a','Tenant A private feedback','test-agent-a','[]','test'),
    ('99990000-0000-0000-0000-000000000002','99666666-6666-6666-6666-666666666666','99888888-8888-8888-8888-888888888888','/b','Tenant B private feedback','test-agent-b','[]','test'),
    ('99990000-0000-0000-0000-000000000003',NULL,NULL,'/orphan','Orphan feedback must not be public','test-agent','[]','test')
  ON CONFLICT(id) DO NOTHING;
  INSERT INTO public.analytics_events(id,business_id,staff_id,event_name,meta) VALUES
    ('99990000-0000-0000-0000-000000000011','99555555-5555-5555-5555-555555555555','99777777-7777-7777-7777-777777777777','tenant_a_event','{}'),
    ('99990000-0000-0000-0000-000000000012','99666666-6666-6666-6666-666666666666','99888888-8888-8888-8888-888888888888','tenant_b_event','{}'),
    ('99990000-0000-0000-0000-000000000013',NULL,NULL,'orphan_event','{}')
  ON CONFLICT(id) DO NOTHING;

  FOR v_trigger IN
    SELECT t.tgname FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='public' AND c.relname='businesses' AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I',v_trigger.tgname);
  END LOOP;
END;
$seed$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims','{"sub":"99111111-1111-1111-1111-111111111111","role":"authenticated"}',true);

DO $assert$
DECLARE v_count integer; v_denied boolean;
BEGIN
  SELECT count(*) INTO v_count FROM public.beta_feedback;
  IF v_count <> 1 THEN RAISE EXCEPTION 'FAIL: tenant A expected one feedback row, got %',v_count; END IF;
  SELECT count(*) INTO v_count FROM public.analytics_events;
  IF v_count <> 1 THEN RAISE EXCEPTION 'FAIL: tenant A expected one analytics row, got %',v_count; END IF;

  INSERT INTO public.beta_feedback(business_id,staff_id,route,description)
  VALUES('99555555-5555-5555-5555-555555555555','99777777-7777-7777-7777-777777777777','/a/new','Own feedback allowed');
  INSERT INTO public.analytics_events(business_id,staff_id,event_name,meta)
  VALUES('99555555-5555-5555-5555-555555555555','99777777-7777-7777-7777-777777777777','own_event','{}');

  v_denied:=false;
  BEGIN
    INSERT INTO public.beta_feedback(business_id,staff_id,route,description)
    VALUES('99666666-6666-6666-6666-666666666666','99888888-8888-8888-8888-888888888888','/b/forged','Cross tenant');
  EXCEPTION WHEN insufficient_privilege THEN v_denied:=true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: cross-tenant beta feedback insert succeeded'; END IF;

  v_denied:=false;
  BEGIN
    INSERT INTO public.beta_feedback(business_id,staff_id,route,description)
    VALUES('99555555-5555-5555-5555-555555555555','99888888-8888-8888-8888-888888888888','/a/forged','Forged staff');
  EXCEPTION WHEN insufficient_privilege THEN v_denied:=true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: forged staff beta feedback insert succeeded'; END IF;

  v_denied:=false;
  BEGIN
    INSERT INTO public.analytics_events(business_id,staff_id,event_name,meta)
    VALUES('99666666-6666-6666-6666-666666666666','99888888-8888-8888-8888-888888888888','cross_tenant_event','{}');
  EXCEPTION WHEN insufficient_privilege THEN v_denied:=true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: cross-tenant analytics insert succeeded'; END IF;

  v_denied:=false;
  BEGIN
    INSERT INTO public.beta_feedback(business_id,staff_id,route,description)
    VALUES(NULL,NULL,'/orphan/new','Orphan feedback insert');
  EXCEPTION WHEN insufficient_privilege THEN v_denied:=true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: NULL-business beta feedback insert succeeded'; END IF;

  v_denied:=false;
  BEGIN
    INSERT INTO public.analytics_events(business_id,staff_id,event_name,meta)
    VALUES(NULL,NULL,'orphan_event_insert','{}');
  EXCEPTION WHEN insufficient_privilege THEN v_denied:=true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: NULL-business analytics insert succeeded'; END IF;

  v_denied:=false;
  BEGIN
    INSERT INTO public.analytics_events(business_id,staff_id,event_name,meta)
    VALUES('99555555-5555-5555-5555-555555555555','99888888-8888-8888-8888-888888888888','forged_staff_event','{}');
  EXCEPTION WHEN insufficient_privilege THEN v_denied:=true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: forged staff analytics insert succeeded'; END IF;


  v_denied:=false;
  BEGIN
    PERFORM public.track_analytics_event('forged_staff_event','{}','99555555-5555-5555-5555-555555555555','99888888-8888-8888-8888-888888888888');
  EXCEPTION WHEN raise_exception THEN v_denied:=true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: analytics RPC accepted forged staff ID'; END IF;

  PERFORM public.track_analytics_event('own_rpc_event','{}','99555555-5555-5555-5555-555555555555','99777777-7777-7777-7777-777777777777');
  SELECT count(*) INTO v_count FROM public.analytics_events
  WHERE business_id='99555555-5555-5555-5555-555555555555' AND event_name='own_rpc_event';
  IF v_count <> 1 THEN RAISE EXCEPTION 'FAIL: valid analytics RPC did not persist'; END IF;

  RAISE NOTICE 'PASS: beta feedback and analytics events enforce tenant ownership and staff identity';
END;
$assert$;

ROLLBACK;
