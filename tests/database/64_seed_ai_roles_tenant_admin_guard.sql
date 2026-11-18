-- GovernanceHub uses this RPC to initialize the AI role architecture.
-- Verify owner success, retry idempotency, non-member denial and trusted server
-- behavior on the disposable CI database. All fixture/data changes roll back.
BEGIN;

DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  -- Avoid invoking unrelated business-created side effects in this isolated
  -- database contract test. The trigger state is restored before assertions.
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

  INSERT INTO auth.users (id, email) VALUES
    ('64000000-0000-4000-8000-000000000001', 'seed-ai-owner@tests.invalid')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('64000000-0000-4000-8000-000000000003', 'Seed AI Roles Test Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('64000000-0000-4000-8000-000000000002', 'Seed AI Roles Test Business',
     '64000000-0000-4000-8000-000000000003')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff
    (id, business_id, user_id, name, email, role, member_kind)
  VALUES
    ('64000000-0000-4000-8000-000000000004',
     '64000000-0000-4000-8000-000000000002',
     '64000000-0000-4000-8000-000000000001',
     'Seed AI Roles Owner', 'seed-ai-owner@tests.invalid', 'owner', 'owner')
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

DO $ads_gate_seed_ai_roles_privileges$
DECLARE
  v_oid oid := to_regprocedure('public.seed_ai_roles(uuid)');
  v_def text;
BEGIN
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'seed_ai_roles(uuid) is missing';
  END IF;
  IF has_function_privilege('anon', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute seed_ai_roles';
  END IF;
  IF NOT has_function_privilege('authenticated', v_oid, 'EXECUTE')
     OR NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'seed_ai_roles grants are incorrect';
  END IF;

  SELECT pg_get_functiondef(v_oid) INTO v_def;
  IF position('has_business_role' IN v_def) = 0
     OR position('owner' IN v_def) = 0
     OR position('admin' IN v_def) = 0
     OR position('search_path' IN v_def) = 0
     OR position('pg_advisory_xact_lock' IN v_def) = 0
     OR position('NOT EXISTS' IN v_def) = 0 THEN
    RAISE EXCEPTION 'seed_ai_roles is missing its tenant-admin/idempotency guard';
  END IF;
END
$ads_gate_seed_ai_roles_privileges$;

DO $ads_gate_seed_ai_roles_owner$
DECLARE
  v_count integer;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    '{"role":"authenticated","sub":"64000000-0000-4000-8000-000000000001"}',
    true
  );
  IF auth.role() <> 'authenticated'
     OR auth.uid() IS DISTINCT FROM '64000000-0000-4000-8000-000000000001'::uuid THEN
    RAISE EXCEPTION 'CI auth shim did not resolve owner JWT claims';
  END IF;

  PERFORM public.seed_ai_roles('64000000-0000-4000-8000-000000000002'::uuid);
  SELECT count(*) INTO v_count
  FROM public.ai_agents
  WHERE business_id = '64000000-0000-4000-8000-000000000002'::uuid;
  IF v_count <> 8 THEN
    RAISE EXCEPTION 'owner seed expected 8 canonical roles, found %', v_count;
  END IF;

  -- A retry must not create a second copy of any canonical role.
  PERFORM public.seed_ai_roles('64000000-0000-4000-8000-000000000002'::uuid);
  SELECT count(*) INTO v_count
  FROM public.ai_agents
  WHERE business_id = '64000000-0000-4000-8000-000000000002'::uuid;
  IF v_count <> 8 THEN
    RAISE EXCEPTION 'repeated seed created duplicates; expected 8 roles, found %', v_count;
  END IF;
END
$ads_gate_seed_ai_roles_owner$;

DO $ads_gate_seed_ai_roles_nonmember$
DECLARE
  v_count integer;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    '{"role":"authenticated","sub":"64000000-0000-4000-8000-000000000005"}',
    true
  );
  BEGIN
    PERFORM public.seed_ai_roles('64000000-0000-4000-8000-000000000002'::uuid);
    RAISE EXCEPTION 'non-member was able to seed AI roles';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      NULL;
  END;

  SELECT count(*) INTO v_count
  FROM public.ai_agents
  WHERE business_id = '64000000-0000-4000-8000-000000000002'::uuid;
  IF v_count <> 8 THEN
    RAISE EXCEPTION 'non-member changed canonical roles; expected 8, found %', v_count;
  END IF;
END
$ads_gate_seed_ai_roles_nonmember$;

DO $ads_gate_seed_ai_roles_service$
BEGIN
  PERFORM set_config('request.jwt.claims', '{"role":"service_role"}', true);
  IF auth.role() <> 'service_role' THEN
    RAISE EXCEPTION 'CI auth.role() shim ignored the service_role JWT claim';
  END IF;
  BEGIN
    PERFORM public.seed_ai_roles(NULL);
    RAISE EXCEPTION 'expected NULL business id to fail the table constraint';
  EXCEPTION
    WHEN SQLSTATE '23502' THEN
      NULL;
  END;
END
$ads_gate_seed_ai_roles_service$;

ROLLBACK;
