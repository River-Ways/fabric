-- Analytics RPC contract regression: named PostgREST arguments must resolve to
-- one canonical text overload; the legacy enum overload remains positional-only.

BEGIN;

DO $contract$
DECLARE
  v_text_oid oid;
  v_enum_oid oid;
  v_argnames text[];
  v_category_type text;
BEGIN
  SELECT format_type(a.atttypid, a.atttypmod)
    INTO v_category_type
  FROM pg_attribute a
  WHERE a.attrelid = 'public.analytics_events'::regclass
    AND a.attname = 'category'
    AND NOT a.attisdropped;

  IF v_category_type IS DISTINCT FROM 'text' THEN
    RAISE EXCEPTION 'TEST FAIL: canonical analytics_events.category must be text, found %', v_category_type;
  END IF;
  SELECT p.oid, p.proargnames
    INTO v_text_oid, v_argnames
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'record_analytics_event'
    AND p.proargtypes[3] = 'text'::regtype
    AND p.proargtypes[4] = 'text'::regtype
    AND p.pronargs = 10;

  IF v_text_oid IS NULL OR NOT ('p_category' = ANY(v_argnames)) THEN
    RAISE EXCEPTION 'TEST FAIL: canonical text analytics overload with p_category is missing';
  END IF;

  SELECT p.oid, p.proargnames
    INTO v_enum_oid, v_argnames
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'record_analytics_event'
    AND p.proargtypes[3] = 'text'::regtype
    AND p.proargtypes[4] = 'public.event_category'::regtype
    AND p.pronargs = 10;

  IF v_enum_oid IS NULL OR 'p_category' = ANY(v_argnames)
     OR NOT ('p_legacy_category' = ANY(v_argnames)) THEN
    RAISE EXCEPTION 'TEST FAIL: enum compatibility overload still collides with named API arguments';
  END IF;

  IF has_function_privilege('anon', v_text_oid, 'EXECUTE')
     OR NOT has_function_privilege('authenticated', v_text_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: canonical analytics API privileges are incorrect';
  END IF;

  IF has_function_privilege('anon', v_enum_oid, 'EXECUTE')
     OR has_function_privilege('authenticated', v_enum_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: positional enum compatibility overload is exposed to API roles';
  END IF;
END
$contract$;

-- Verify the exact named-argument call used by the frontend succeeds as an
-- authenticated member, and that a sibling business is rejected by the guard.
DO $fixture$
DECLARE
  trigger_row record;
BEGIN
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

  INSERT INTO public.organizations (id, name)
  VALUES ('e8000000-0000-8000-8000-000000000001', 'Analytics RPC Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e8000000-0000-8000-8000-000000000002', 'Analytics Business A', 'e8000000-0000-8000-8000-000000000001'),
    ('e8000000-0000-8000-8000-000000000003', 'Analytics Business B', 'e8000000-0000-8000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email)
  VALUES ('e8000000-0000-8000-8000-000000000004', 'analytics-member@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (
    id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active
  ) VALUES (
    'e8000000-0000-8000-8000-000000000005',
    'e8000000-0000-8000-8000-000000000002',
    'e8000000-0000-8000-8000-000000000004',
    'Analytics Member', 'Analytics Member', 'analytics-member@probe.test',
    'staff', 'staff', true, true
  )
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
END
$fixture$;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"e8000000-0000-8000-8000-000000000004","role":"authenticated"}',
  true
);

DO $behavior$
DECLARE
  v_event_id uuid;
BEGIN
  v_event_id := public.record_analytics_event(
    p_business_id => 'e8000000-0000-8000-8000-000000000002',
    p_user_id => 'e8000000-0000-8000-8000-000000000004',
    p_event_name => 'named-argument-contract',
    p_category => 'user_action',
    p_metadata => '{"source":"database-regression"}'::jsonb
  );

  IF v_event_id IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated named-argument analytics call did not create an event';
  END IF;

  v_event_id := public.record_analytics_event(
    p_business_id => 'e8000000-0000-8000-8000-000000000003',
    p_user_id => 'e8000000-0000-8000-8000-000000000004',
    p_event_name => 'cross-business-contract',
    p_category => 'user_action',
    p_metadata => '{}'::jsonb
  );

  IF v_event_id IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: analytics RPC accepted a sibling business';
  END IF;

  -- Exercise the positional compatibility path used by update_user_engagement.
  PERFORM public.update_user_engagement(
    'e8000000-0000-8000-8000-000000000004',
    'analytics-compat-session',
    'session_start',
    12
  );

  IF NOT EXISTS (
    SELECT 1 FROM public.analytics_events
    WHERE business_id = 'e8000000-0000-8000-8000-000000000002'
      AND user_id = 'e8000000-0000-8000-8000-000000000004'
      AND event_name = 'session_start'
      AND category = 'engagement'
      AND metadata->>'session_id' = 'analytics-compat-session'
      AND duration_ms = 12000
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: update_user_engagement positional analytics compatibility path failed';
  END IF;
END
$behavior$;

RESET ROLE;
ROLLBACK;
