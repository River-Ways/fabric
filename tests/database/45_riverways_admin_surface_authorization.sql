-- River Ways platform surfaces: authorization boundary regression.
-- The unified admin centre must use riverways_admins exclusively. A tenant
-- owner and a legacy platform_admins member are both denied; only the
-- riverways_admins member is allowed.
BEGIN;

DO $$
DECLARE
  r record;
BEGIN
  -- Test users are deliberately separate: tenant owner, legacy platform
  -- operator, and River Ways administrator.
  INSERT INTO auth.users (id, email) VALUES
    ('45450000-0000-0000-0000-000000000001', 'owner@tenant-admin-test.invalid'),
    ('45450000-0000-0000-0000-000000000002', 'legacy-platform@tenant-admin-test.invalid'),
    ('45450000-0000-0000-0000-000000000003', 'riverways-admin@tenant-admin-test.invalid')
  ON CONFLICT (id) DO NOTHING;

  -- Give the first identity a real tenant-owner membership. This must not
  -- grant any River Ways platform capability.
  FOR r IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', r.tgname);
  END LOOP;

  INSERT INTO public.organizations (id, name)
  VALUES ('45450000-0000-0000-0000-000000000010', 'River Ways Admin Test Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES (
    '45450000-0000-0000-0000-000000000020',
    'Tenant Owner Must Not Be Platform Admin',
    '45450000-0000-0000-0000-000000000010'
  )
  ON CONFLICT (id) DO NOTHING;

  FOR r IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', r.tgname);
  END LOOP;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind)
  VALUES (
    '45450000-0000-0000-0000-000000000030',
    '45450000-0000-0000-0000-000000000020',
    '45450000-0000-0000-0000-000000000001',
    'Tenant Owner',
    'owner@tenant-admin-test.invalid',
    'owner',
    'owner'
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.platform_admins (email, label)
  VALUES ('legacy-platform@tenant-admin-test.invalid', 'Legacy platform admin test')
  ON CONFLICT (email) DO NOTHING;

  INSERT INTO public.riverways_admins (email, added_by)
  VALUES ('riverways-admin@tenant-admin-test.invalid', 'authorization regression test')
  ON CONFLICT (email) DO NOTHING;
END $$;

SET LOCAL ROLE authenticated;

DO $$
DECLARE
  v_payload jsonb;
  v_user record;
BEGIN
  -- Tenant owner and legacy platform allowlist members must both be denied.
  FOR v_user IN
    SELECT *
    FROM (VALUES
      ('45450000-0000-0000-0000-000000000001'::uuid, 'owner@tenant-admin-test.invalid'::text),
      ('45450000-0000-0000-0000-000000000002'::uuid, 'legacy-platform@tenant-admin-test.invalid'::text)
    ) AS denied_users(id, email)
  LOOP
    PERFORM set_config(
      'request.jwt.claims',
      json_build_object('sub', v_user.id::text, 'role', 'authenticated')::text,
      true
    );

    IF public.is_riverways_admin() THEN
      RAISE EXCEPTION 'FAIL: non-River-Ways identity % passed is_riverways_admin()', v_user.email;
    END IF;

    v_payload := public.platform_ops();
    IF COALESCE((v_payload->>'authorized')::boolean, false)
       OR v_payload ? 'systems'
       OR v_payload ? 'integrations'
       OR v_payload ? 'incidents' THEN
      RAISE EXCEPTION 'FAIL: non-River-Ways identity % received platform_ops data', v_user.email;
    END IF;

    v_payload := public.builder_dashboard();
    IF COALESCE((v_payload->>'authorized')::boolean, false)
       OR v_payload->'onboarding_conversion' IS DISTINCT FROM 'null'::jsonb
       OR v_payload->'cross_business_adoption' IS DISTINCT FROM '[]'::jsonb
       OR v_payload->'sector_module_usage' IS DISTINCT FROM '[]'::jsonb THEN
      RAISE EXCEPTION 'FAIL: non-River-Ways identity % received Product Insights data', v_user.email;
    END IF;

    v_payload := public.list_platform_oncall();
    IF COALESCE((v_payload->>'authorized')::boolean, false)
       OR v_payload->'contacts' IS DISTINCT FROM '[]'::jsonb THEN
      RAISE EXCEPTION 'FAIL: non-River-Ways identity % received platform on-call contacts', v_user.email;
    END IF;

    v_payload := public.list_platform_thresholds();
    IF COALESCE((v_payload->>'authorized')::boolean, false)
       OR v_payload->'thresholds' IS DISTINCT FROM '[]'::jsonb THEN
      RAISE EXCEPTION 'FAIL: non-River-Ways identity % received platform thresholds', v_user.email;
    END IF;

    -- Mutation RPCs must raise the authorization SQLSTATE, not silently write.
    BEGIN
      PERFORM public.resolve_platform_error('45450000-0000-0000-0000-000000000040', 'test');
      RAISE EXCEPTION 'FAIL: resolve_platform_error accepted %', v_user.email;
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    BEGIN
      PERFORM public.update_platform_incident('45450000-0000-0000-0000-000000000041', 'resolved', 'test', NULL);
      RAISE EXCEPTION 'FAIL: update_platform_incident accepted %', v_user.email;
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    BEGIN
      PERFORM public.investigate_business_incident(
        '45450000-0000-0000-0000-000000000041',
        '45450000-0000-0000-0000-000000000020',
        'unauthorized regression test',
        ARRAY['businesses']::text[]
      );
      RAISE EXCEPTION 'FAIL: investigate_business_incident accepted %', v_user.email;
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    BEGIN
      PERFORM public.upsert_platform_oncall(NULL, 'unauthorized', NULL, NULL, NULL, NULL);
      RAISE EXCEPTION 'FAIL: upsert_platform_oncall accepted %', v_user.email;
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    BEGIN
      PERFORM public.delete_platform_oncall('45450000-0000-0000-0000-000000000042');
      RAISE EXCEPTION 'FAIL: delete_platform_oncall accepted %', v_user.email;
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;

    BEGIN
      PERFORM public.update_platform_threshold('unauthorized-test', NULL, NULL, NULL);
      RAISE EXCEPTION 'FAIL: update_platform_threshold accepted %', v_user.email;
    EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
    END;
  END LOOP;

  -- River Ways allowlist membership alone grants the unified platform surface.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object(
      'sub', '45450000-0000-0000-0000-000000000003',
      'role', 'authenticated'
    )::text,
    true
  );

  IF NOT public.is_riverways_admin() THEN
    RAISE EXCEPTION 'FAIL: River Ways allowlisted identity was denied';
  END IF;

  v_payload := public.platform_ops();
  IF NOT COALESCE((v_payload->>'authorized')::boolean, false) THEN
    RAISE EXCEPTION 'FAIL: River Ways administrator could not read platform_ops';
  END IF;

  v_payload := public.builder_dashboard();
  IF NOT COALESCE((v_payload->>'authorized')::boolean, false) THEN
    RAISE EXCEPTION 'FAIL: River Ways administrator could not read builder_dashboard';
  END IF;

  IF NOT (
    v_payload ? 'onboarding_conversion'
    AND v_payload ? 'cross_business_adoption'
    AND v_payload ? 'sector_module_usage'
    AND v_payload->>'data_scope' = 'aggregate_only_no_business_pii'
  ) THEN
    RAISE EXCEPTION 'FAIL: Product Insights aggregate payload contract is incomplete';
  END IF;

  v_payload := public.list_platform_oncall();
  IF NOT COALESCE((v_payload->>'authorized')::boolean, false) THEN
    RAISE EXCEPTION 'FAIL: River Ways administrator could not read platform on-call contacts';
  END IF;

  v_payload := public.list_platform_thresholds();
  IF NOT COALESCE((v_payload->>'authorized')::boolean, false) THEN
    RAISE EXCEPTION 'FAIL: River Ways administrator could not read platform thresholds';
  END IF;

  RAISE NOTICE 'PASS: tenant owner denied; legacy platform allowlist denied; River Ways allowlist authorized';
END $$;

ROLLBACK;
