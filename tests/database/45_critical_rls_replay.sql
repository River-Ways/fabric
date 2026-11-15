-- Reapply the critical RLS policy migration twice and prove the final policy set
-- remains singular and tenant-scoped. Executed after the full migration chain.

\ir ../../supabase/migrations/074_critical_rls_fix.sql
\ir ../../supabase/migrations/074_critical_rls_fix.sql

DO $assert$
DECLARE
  v_count integer;
  v_broad integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND policyname IN (
      'businesses_own_select', 'businesses_own_update',
      'staff_business_select', 'staff_self_update', 'staff_admin_manage',
      'branding_business_select', 'branding_business_update', 'branding_business_insert',
      'user_xp_own_select', 'user_xp_own_insert', 'user_xp_own_update', 'user_xp_own_delete'
    );

  IF v_count <> 12 THEN
    RAISE EXCEPTION 'TEST FAIL: expected 12 canonical RLS policies after replay, found %', v_count;
  END IF;

  SELECT count(*) INTO v_broad
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename IN ('businesses', 'staff', 'business_branding', 'user_xp')
    AND (
      COALESCE(qual, '') = 'true'
      OR COALESCE(with_check, '') = 'true'
      OR policyname ILIKE '%allow all%'
    );

  IF v_broad <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % broad permissive policy/policies remain on critical tenant tables', v_broad;
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('businesses', 'staff', 'business_branding', 'user_xp')
      AND policyname IN (
        'businesses_own_select', 'businesses_own_update',
        'staff_business_select', 'staff_self_update', 'staff_admin_manage',
        'branding_business_select', 'branding_business_update', 'branding_business_insert',
        'user_xp_own_select', 'user_xp_own_insert', 'user_xp_own_update', 'user_xp_own_delete'
      )
      AND permissive <> 'PERMISSIVE'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: canonical policy unexpectedly became restrictive';
  END IF;

  RAISE NOTICE 'PASS: critical RLS migration reapplies twice without duplicate or broad policies';
END
$assert$;

-- Behavioral tenant-isolation probe: policy catalogs are insufficient unless
-- actual authenticated queries and writes respect the business boundary.
BEGIN;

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
  VALUES ('e5000000-0000-5000-8000-000000000001', 'RLS Replay Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e5000000-0000-5000-8000-000000000002', 'RLS Business A', 'e5000000-0000-5000-8000-000000000001'),
    ('e5000000-0000-5000-8000-000000000003', 'RLS Business B', 'e5000000-0000-5000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e5000000-0000-5000-8000-000000000004', 'rls-member-a@probe.test'),
    ('e5000000-0000-5000-8000-000000000005', 'rls-member-b@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (
    id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active
  ) VALUES
    ('e5000000-0000-5000-8000-000000000006',
     'e5000000-0000-5000-8000-000000000002',
     'e5000000-0000-5000-8000-000000000004',
     'RLS Member A', 'RLS Member A', 'rls-member-a@probe.test', 'staff', 'staff', true, true),
    ('e5000000-0000-5000-8000-000000000007',
     'e5000000-0000-5000-8000-000000000003',
     'e5000000-0000-5000-8000-000000000005',
     'RLS Member B', 'RLS Member B', 'rls-member-b@probe.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.user_xp (user_id, xp_total)
  VALUES
    ('e5000000-0000-5000-8000-000000000004', 10),
    ('e5000000-0000-5000-8000-000000000005', 20)
  ON CONFLICT (user_id) DO NOTHING;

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
  '{"sub":"e5000000-0000-5000-8000-000000000004","role":"authenticated"}',
  true
);

DO $tenant_access$
DECLARE
  v_count integer;
  v_changed integer;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.businesses
  WHERE id IN (
    'e5000000-0000-5000-8000-000000000002',
    'e5000000-0000-5000-8000-000000000003'
  );
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: business SELECT leaked across tenant boundary (visible rows=%)', v_count;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.staff
  WHERE business_id IN (
    'e5000000-0000-5000-8000-000000000002',
    'e5000000-0000-5000-8000-000000000003'
  );
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: staff SELECT leaked across tenant boundary (visible rows=%)', v_count;
  END IF;

  SELECT count(*) INTO v_count FROM public.user_xp;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: user_xp SELECT is not restricted to the authenticated user (visible rows=%)', v_count;
  END IF;

  UPDATE public.businesses
  SET name = 'Cross-tenant write must not land'
  WHERE id = 'e5000000-0000-5000-8000-000000000003';
  GET DIAGNOSTICS v_changed = ROW_COUNT;
  IF v_changed <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: cross-business UPDATE changed a foreign business row';
  END IF;

  UPDATE public.staff
  SET name = 'Cross-tenant write must not land'
  WHERE id = 'e5000000-0000-5000-8000-000000000007';
  GET DIAGNOSTICS v_changed = ROW_COUNT;
  IF v_changed <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: cross-business UPDATE changed a foreign staff row';
  END IF;

  UPDATE public.user_xp
  SET xp_total = 999
  WHERE user_id = 'e5000000-0000-5000-8000-000000000005';
  GET DIAGNOSTICS v_changed = ROW_COUNT;
  IF v_changed <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated user modified another user XP row';
  END IF;

  -- A staff member must not promote their own role through the profile policy.
  BEGIN
    UPDATE public.staff SET role = 'owner'
    WHERE user_id = 'e5000000-0000-5000-8000-000000000004';
    RAISE EXCEPTION 'TEST FAIL: staff member promoted their own role';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: staff self-role escalation denied';
  END;

  -- Nor may a user move their own staff identity into another tenant.
  BEGIN
    UPDATE public.staff
    SET business_id = 'e5000000-0000-5000-8000-000000000003'
    WHERE user_id = 'e5000000-0000-5000-8000-000000000004';
    RAISE EXCEPTION 'TEST FAIL: staff member moved their identity to another business';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: staff self tenant reassignment denied';
  END;

  RAISE NOTICE 'PASS: business, staff, and XP RLS enforce tenant/user boundaries and prevent self-escalation';
END
$tenant_access$;

ROLLBACK;
