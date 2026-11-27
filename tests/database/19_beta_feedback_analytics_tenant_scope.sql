-- Regression: beta feedback and analytics events must be tenant-bound.
-- Run after the complete migration chain with a privileged database test role.

BEGIN;
CREATE SCHEMA IF NOT EXISTS tests;

DO $seed$
DECLARE
  v_trigger record;
BEGIN
  FOR v_trigger IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'businesses'
      AND NOT t.tgisinternal AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', v_trigger.tgname);
  END LOOP;

  INSERT INTO auth.users (id, email) VALUES
    ('99111111-1111-1111-1111-111111111111', 'godmode-owner-a@test.invalid'),
    ('99222222-2222-2222-2222-222222222222', 'godmode-owner-b@test.invalid')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('99333333-3333-3333-3333-333333333333', 'Godmode Org A'),
    ('99444444-4444-4444-4444-444444444444', 'Godmode Org B')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('99555555-5555-5555-5555-555555555555', 'Godmode Business A', '99333333-3333-3333-3333-333333333333'),
    ('99666666-6666-6666-6666-666666666666', 'Godmode Business B', '99444444-4444-4444-4444-444444444444')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind) VALUES
    ('99777777-7777-7777-7777-777777777777', '99555555-5555-5555-5555-555555555555', '99111111-1111-1111-1111-111111111111', 'Godmode Owner A', 'godmode-owner-a@test.invalid', 'owner', 'owner'),
    ('99888888-8888-8888-8888-888888888888', '99666666-6666-6666-6666-666666666666', '99222222-2222-2222-2222-222222222222', 'Godmode Owner B', 'godmode-owner-b@test.invalid', 'owner', 'owner')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.beta_feedback (id, business_id, staff_id, route, description, user_agent, console_errors, app_version) VALUES
    ('99990000-0000-0000-0000-000000000001', '99555555-5555-5555-5555-555555555555', '99777777-7777-7777-7777-777777777777', '/a', 'Tenant A private feedback', 'test-agent-a', '[]', 'test'),
    ('99990000-0000-0000-0000-000000000002', '99666666-6666-6666-6666-666666666666', '99888888-8888-8888-8888-888888888888', '/b', 'Tenant B private feedback', 'test-agent-b', '[]', 'test'),
    ('99990000-0000-0000-0000-000000000003', NULL, NULL, '/orphan', 'Orphan feedback must not be public', 'test-agent', '[]', 'test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.analytics_events (id, business_id, staff_id, user_id, event_name, meta) VALUES
    ('99990000-0000-0000-0000-000000000011', '99555555-5555-5555-5555-555555555555', '99777777-7777-7777-7777-777777777777', '99111111-1111-1111-1111-111111111111', 'tenant_a_event', '{}'),
    ('99990000-0000-0000-0000-000000000012', '99666666-6666-6666-6666-666666666666', '99888888-8888-8888-8888-888888888888', '99222222-2222-2222-2222-222222222222', 'tenant_b_event', '{}'),
    ('99990000-0000-0000-0000-000000000013', NULL, NULL, NULL, 'orphan_event', '{}'),
    -- User A must not read their own event row from business B.
    ('99990000-0000-0000-0000-000000000014', '99666666-6666-6666-6666-666666666666', '99888888-8888-8888-8888-888888888888', '99111111-1111-1111-1111-111111111111', 'cross_business_user_event', '{}')
  ON CONFLICT (id) DO NOTHING;

  FOR v_trigger IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'businesses'
      AND NOT t.tgisinternal AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', v_trigger.tgname);
  END LOOP;
END;
$seed$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"99111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

DO $assert$
DECLARE
  v_count integer;
  v_denied boolean;
BEGIN
  SELECT count(*) INTO v_count FROM public.beta_feedback;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: tenant A expected one beta feedback row, got %', v_count;
  END IF;

  SELECT count(*) INTO v_count FROM public.analytics_events;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: tenant A expected one analytics event row, got %', v_count;
  END IF;

  INSERT INTO public.beta_feedback (business_id, staff_id, route, description)
  VALUES ('99555555-5555-5555-5555-555555555555', '99777777-7777-7777-7777-777777777777', '/a/new', 'Own feedback is allowed');

  INSERT INTO public.analytics_events (business_id, staff_id, user_id, event_name, meta)
  VALUES ('99555555-5555-5555-5555-555555555555', '99777777-7777-7777-7777-777777777777', '99111111-1111-1111-1111-111111111111', 'own_event', '{}');

  v_denied := false;
  BEGIN
    INSERT INTO public.beta_feedback (business_id, staff_id, route, description)
    VALUES ('99666666-6666-6666-6666-666666666666', '99888888-8888-8888-8888-888888888888', '/b/forged', 'Cross-tenant feedback');
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: cross-tenant beta feedback insert succeeded'; END IF;

  v_denied := false;
  BEGIN
    INSERT INTO public.beta_feedback (business_id, staff_id, route, description)
    VALUES ('99555555-5555-5555-5555-555555555555', '99888888-8888-8888-8888-888888888888', '/a/forged', 'Forged staff feedback');
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: forged staff beta feedback insert succeeded'; END IF;

  v_denied := false;
  BEGIN
    INSERT INTO public.analytics_events (business_id, staff_id, user_id, event_name, meta)
    VALUES ('99666666-6666-6666-6666-666666666666', '99888888-8888-8888-8888-888888888888', '99111111-1111-1111-1111-111111111111', 'cross_tenant_event', '{}');
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: cross-tenant analytics insert succeeded'; END IF;

  v_denied := false;
  BEGIN
    INSERT INTO public.analytics_events (business_id, staff_id, user_id, event_name, meta)
    VALUES ('99555555-5555-5555-5555-555555555555', '99777777-7777-7777-7777-777777777777', '99222222-2222-2222-2222-222222222222', 'forged_user_event', '{}');
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: analytics insert accepted forged user ID'; END IF;

  v_denied := false;
  BEGIN
    PERFORM public.track_analytics_event(
      'forged_staff_event', '{}',
      '99555555-5555-5555-5555-555555555555',
      '99888888-8888-8888-8888-888888888888'
    );
  EXCEPTION WHEN raise_exception THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: analytics RPC accepted forged staff ID'; END IF;

  PERFORM public.track_analytics_event(
    'own_rpc_event', '{}',
    '99555555-5555-5555-5555-555555555555',
    '99777777-7777-7777-7777-777777777777'
  );

  v_denied := false;
  BEGIN
    PERFORM public.record_analytics_event(
      p_business_id := '99555555-5555-5555-5555-555555555555',
      p_user_id := '99222222-2222-2222-2222-222222222222',
      p_event_name := 'forged_user_rpc_event',
      p_category := 'user_action'::text,
      p_metadata := '{}'::jsonb
    );
  EXCEPTION WHEN raise_exception THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: record_analytics_event accepted forged user ID'; END IF;

  v_denied := false;
  BEGIN
    PERFORM public.record_analytics_event(
      p_business_id := '99666666-6666-6666-6666-666666666666',
      p_user_id := '99111111-1111-1111-1111-111111111111',
      p_event_name := 'cross_tenant_rpc_event',
      p_category := 'user_action'::text,
      p_metadata := '{}'::jsonb
    );
  EXCEPTION WHEN raise_exception THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'FAIL: record_analytics_event accepted cross-tenant business'; END IF;

  PERFORM public.record_analytics_event(
    p_business_id := '99555555-5555-5555-5555-555555555555',
    p_user_id := '99111111-1111-1111-1111-111111111111',
    p_event_name := 'own_record_event',
    p_category := 'user_action'::text,
    p_metadata := '{}'::jsonb
  );

  SELECT count(*) INTO v_count
  FROM public.analytics_events
  WHERE business_id = '99555555-5555-5555-5555-555555555555'
    AND event_name IN ('own_rpc_event', 'own_record_event');
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'FAIL: valid analytics RPCs did not persist for the caller';
  END IF;

  IF (SELECT prosecdef FROM pg_proc WHERE oid = to_regprocedure('public.track_analytics_event(text,jsonb,uuid,uuid)')) THEN
    RAISE EXCEPTION 'FAIL: track_analytics_event runs as SECURITY DEFINER';
  END IF;

  IF (SELECT prosecdef FROM pg_proc WHERE oid = to_regprocedure('public.record_analytics_event(uuid,uuid,text,text,text,text,text,jsonb,integer,text)')) THEN
    RAISE EXCEPTION 'FAIL: record_analytics_event runs as SECURITY DEFINER';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.record_analytics_event(uuid,uuid,text,text,text,text,text,jsonb,integer,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated cannot execute canonical record_analytics_event';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'record_analytics_event'
      AND pg_get_function_identity_arguments(p.oid) <> 'uuid, uuid, text, text, text, text, text, jsonb, integer, text'
      AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
  ) THEN
    RAISE EXCEPTION 'FAIL: authenticated can execute a legacy record_analytics_event overload';
  END IF;

  RAISE NOTICE 'PASS: beta feedback and analytics events enforce tenant ownership and caller identity';
END;
$assert$;

ROLLBACK;
