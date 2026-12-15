-- Unified business search must use an explicit server-authorized tenant.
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
  VALUES ('ec000000-0000-7000-8000-000000000001', 'Search Scope Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('ec000000-0000-7000-8000-000000000002', 'Search Scope A', 'ec000000-0000-7000-8000-000000000001'),
    ('ec000000-0000-7000-8000-000000000003', 'Search Scope B', 'ec000000-0000-7000-8000-000000000001'),
    ('ec000000-0000-7000-8000-000000000004', 'Search Scope C', 'ec000000-0000-7000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('ec000000-0000-7000-8000-000000000005', 'search-multi@probe.test'),
    ('ec000000-0000-7000-8000-000000000006', 'search-single@probe.test'),
    ('ec000000-0000-7000-8000-000000000010', 'search-null-flags@probe.test'),
    ('ec000000-0000-7000-8000-000000000012', 'search-explicit-inactive@probe.test'),
    ('ec000000-0000-7000-8000-000000000014', 'search-org-only@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organization_memberships (organization_id, user_id, role, is_active)
  VALUES ('ec000000-0000-7000-8000-000000000001', 'ec000000-0000-7000-8000-000000000014', 'group_admin', true)
  ON CONFLICT (organization_id, user_id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    ('ec000000-0000-7000-8000-000000000007', 'ec000000-0000-7000-8000-000000000002',
     'ec000000-0000-7000-8000-000000000005', 'Search Target A', 'Search Target A', 'search.a@probe.test', 'staff', 'staff', true, true),
    ('ec000000-0000-7000-8000-000000000008', 'ec000000-0000-7000-8000-000000000003',
     'ec000000-0000-7000-8000-000000000005', 'Search Target B', 'Search Target B', 'search.b@probe.test', 'staff', 'staff', true, true),
    ('ec000000-0000-7000-8000-000000000009', 'ec000000-0000-7000-8000-000000000002',
     'ec000000-0000-7000-8000-000000000006', 'Search Single', 'Search Single', 'search.single@probe.test', 'staff', 'staff', true, true),
    ('ec000000-0000-7000-8000-000000000011', 'ec000000-0000-7000-8000-000000000004',
     'ec000000-0000-7000-8000-000000000010', 'Search Nullable', 'Search Nullable', 'search.nullable@probe.test', 'staff', 'staff', NULL, NULL),
    ('ec000000-0000-7000-8000-000000000013', 'ec000000-0000-7000-8000-000000000004',
     'ec000000-0000-7000-8000-000000000012', 'Search Inactive', 'Search Inactive', 'search.inactive@probe.test', 'staff', 'staff', false, true)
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
  v_result jsonb;
  v_results jsonb;
BEGIN
  IF to_regprocedure('public.business_search(text,text[],integer)') IS NOT NULL
     OR to_regprocedure('public.business_search(text,text[],integer,uuid)') IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: business_search does not expose only the explicit-business signature';
  END IF;
  IF NOT has_function_privilege('authenticated','public.business_search(text,text[],integer,uuid)','EXECUTE')
     OR has_function_privilege('anon','public.business_search(text,text[],integer,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: business_search grants are not authenticated-only';
  END IF;

  IF position('GET_CURRENT_ACCESSIBLE_BUSINESSES' IN upper(pg_get_functiondef('public.business_search(text,text[],integer,uuid)'::regprocedure))) = 0
     OR position('GET_CURRENT_STAFF' IN upper(pg_get_functiondef('public.business_search(text,text[],integer,uuid)'::regprocedure))) > 0
     OR position('ANY(P_TYPES)' IN upper(pg_get_functiondef('public.business_search(text,text[],integer,uuid)'::regprocedure))) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: business_search does not use the explicit accessible-business boundary';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'ec000000-0000-7000-8000-000000000005', 'role', 'authenticated')::text,
    false
  );

  v_result := public.business_search('Search Target', ARRAY['staff'], 20, 'ec000000-0000-7000-8000-000000000002');
  v_results := v_result->'results';
  IF COALESCE((v_result->>'authorized')::boolean,false) IS NOT TRUE
     OR jsonb_array_length(v_results) <> 1
     OR v_results->0->>'title' <> 'Search Target A' THEN
    RAISE EXCEPTION 'TEST FAIL: explicit business A search returned another tenant or no result';
  END IF;

  v_result := public.business_search('Search Target', ARRAY['staff'], 20, 'ec000000-0000-7000-8000-000000000003');
  v_results := v_result->'results';
  IF COALESCE((v_result->>'authorized')::boolean,false) IS NOT TRUE
     OR jsonb_array_length(v_results) <> 1
     OR v_results->0->>'title' <> 'Search Target B' THEN
    RAISE EXCEPTION 'TEST FAIL: explicit business B search returned another tenant or no result';
  END IF;

  v_result := public.business_search('Search Target', ARRAY['staff'], 20, NULL);
  IF COALESCE((v_result->>'authorized')::boolean,true) IS NOT FALSE
     OR v_result->>'note' <> 'business_id_required' THEN
    RAISE EXCEPTION 'TEST FAIL: multi-business search silently inferred a tenant';
  END IF;

  v_result := public.business_search('Search Target', ARRAY['staff'], 20, 'ec000000-0000-7000-8000-000000000004');
  IF COALESCE((v_result->>'authorized')::boolean,true) IS NOT FALSE
     OR v_result->>'note' <> 'business_not_accessible' THEN
    RAISE EXCEPTION 'TEST FAIL: inaccessible business search was accepted';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'ec000000-0000-7000-8000-000000000006', 'role', 'authenticated')::text,
    false
  );
  v_result := public.business_search('Search Single', ARRAY['staff'], 20, NULL);
  v_results := v_result->'results';
  IF COALESCE((v_result->>'authorized')::boolean,false) IS NOT TRUE
     OR jsonb_array_length(v_results) <> 1
     OR v_results->0->>'title' <> 'Search Single' THEN
    RAISE EXCEPTION 'TEST FAIL: single-business legacy search fallback did not resolve uniquely';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'ec000000-0000-7000-8000-000000000014', 'role', 'authenticated')::text,
    false
  );
  v_result := public.business_search('Search Target', ARRAY['staff'], 20, 'ec000000-0000-7000-8000-000000000003');
  v_results := v_result->'results';
  IF COALESCE((v_result->>'authorized')::boolean,false) IS NOT TRUE
     OR jsonb_array_length(v_results) <> 1
     OR v_results->0->>'title' <> 'Search Target B' THEN
    RAISE EXCEPTION 'TEST FAIL: organization-scope user could not search an explicitly selected accessible subsidiary';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'ec000000-0000-7000-8000-000000000010', 'role', 'authenticated')::text,
    false
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses()
    WHERE business_id = 'ec000000-0000-7000-8000-000000000004'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: nullable active flags were not treated as active by the accessible-business resolver';
  END IF;
  v_result := public.business_search('Search Nullable', ARRAY['staff'], 20, NULL);
  v_results := v_result->'results';
  IF COALESCE((v_result->>'authorized')::boolean,false) IS NOT TRUE
     OR jsonb_array_length(v_results) <> 1
     OR v_results->0->>'title' <> 'Search Nullable' THEN
    RAISE EXCEPTION 'TEST FAIL: nullable active membership could not use the single-business search fallback';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'ec000000-0000-7000-8000-000000000012', 'role', 'authenticated')::text,
    false
  );
  IF EXISTS (
    SELECT 1 FROM public.get_current_accessible_businesses()
    WHERE business_id = 'ec000000-0000-7000-8000-000000000004'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: explicitly inactive membership was treated as accessible';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='organizations'
      AND policyname='organizations_select_member'
      AND lower(qual) LIKE '%coalesce%'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: organization visibility policy does not match nullable active flags';
  END IF;
END
$contract$;

ROLLBACK;
