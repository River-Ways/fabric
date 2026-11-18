-- Repeated owner/admin first-load calls must leave exactly one canonical row per role.
-- A plain staff member must not be able to invoke the SECURITY DEFINER RPC.
BEGIN;

DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('d6500000-0000-4000-8000-000000000003', 'seed-owner@probe.test'),
    ('d6500000-0000-4000-8000-000000000004', 'seed-admin@probe.test'),
    ('d6500000-0000-4000-8000-000000000005', 'seed-staff@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name)
  VALUES ('d6500000-0000-4000-8000-000000000001', 'Seed AI Roles Test Org')
  ON CONFLICT (id) DO NOTHING;

  -- Avoid unrelated business-created side effects; restore every trigger
  -- before the authorization and seeding assertions below.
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

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES (
    'd6500000-0000-4000-8000-000000000002',
    'Seed AI Roles Test Business',
    'd6500000-0000-4000-8000-000000000001'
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

  INSERT INTO public.staff
    (id, business_id, user_id, name, email, role, member_kind, active, is_active)
  VALUES
    ('d6500000-0000-4000-8000-000000000013',
     'd6500000-0000-4000-8000-000000000002',
     'd6500000-0000-4000-8000-000000000003',
     'Seed Owner', 'seed-owner@probe.test', 'owner', 'owner', true, true),
    ('d6500000-0000-4000-8000-000000000014',
     'd6500000-0000-4000-8000-000000000002',
     'd6500000-0000-4000-8000-000000000004',
     'Seed Admin', 'seed-admin@probe.test', 'admin', 'staff', true, true),
    ('d6500000-0000-4000-8000-000000000015',
     'd6500000-0000-4000-8000-000000000002',
     'd6500000-0000-4000-8000-000000000005',
     'Seed Staff', 'seed-staff@probe.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;
END
$fixture$;

-- Owner first-load twice: the second call must be a no-op.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"d6500000-0000-4000-8000-000000000003","role":"authenticated"}',
  true
);
SELECT public.seed_ai_roles('d6500000-0000-4000-8000-000000000002'::uuid);
SELECT public.seed_ai_roles('d6500000-0000-4000-8000-000000000002'::uuid);
RESET ROLE;

DO $owner_idempotency$
DECLARE
  v_roles text[];
BEGIN
  SELECT array_agg(role ORDER BY role)
    INTO v_roles
  FROM public.ai_agents
  WHERE business_id = 'd6500000-0000-4000-8000-000000000002';

  IF v_roles IS DISTINCT FROM ARRAY[
    'analyst','auditor','forecaster','observer',
    'operator','researcher','strategist','teacher'
  ]::text[] THEN
    RAISE EXCEPTION 'owner seeding must produce exactly eight unique canonical roles; got %', v_roles;
  END IF;
END
$owner_idempotency$;

-- Admin is also authorized, but must not add duplicate role rows.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"d6500000-0000-4000-8000-000000000004","role":"authenticated"}',
  true
);
SELECT public.seed_ai_roles('d6500000-0000-4000-8000-000000000002'::uuid);
RESET ROLE;

DO $admin_idempotency$
DECLARE
  v_roles text[];
BEGIN
  SELECT array_agg(role ORDER BY role)
    INTO v_roles
  FROM public.ai_agents
  WHERE business_id = 'd6500000-0000-4000-8000-000000000002';

  IF v_roles IS DISTINCT FROM ARRAY[
    'analyst','auditor','forecaster','observer',
    'operator','researcher','strategist','teacher'
  ]::text[] THEN
    RAISE EXCEPTION 'admin seeding must not duplicate canonical roles; got %', v_roles;
  END IF;
END
$admin_idempotency$;

-- Ordinary staff membership is insufficient for this administrative RPC.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"d6500000-0000-4000-8000-000000000005","role":"authenticated"}',
  true
);
DO $staff_denied$
BEGIN
  BEGIN
    PERFORM public.seed_ai_roles('d6500000-0000-4000-8000-000000000002'::uuid);
    RAISE EXCEPTION 'ordinary staff unexpectedly seeded AI roles';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      NULL;
  END;
END
$staff_denied$;
RESET ROLE;

DO $definition_and_final_state$
DECLARE
  v_oid oid := to_regprocedure('public.seed_ai_roles(uuid)');
  v_def text;
  v_count integer;
BEGIN
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'seed_ai_roles(uuid) is missing';
  END IF;

  SELECT pg_get_functiondef(v_oid) INTO v_def;
  IF position('pg_advisory_xact_lock' IN v_def) = 0
     OR position('NOT EXISTS' IN upper(v_def)) = 0 THEN
    RAISE EXCEPTION 'seed_ai_roles is missing its per-business serialization/idempotency guard';
  END IF;

  SELECT count(*) INTO v_count
  FROM public.ai_agents
  WHERE business_id = 'd6500000-0000-4000-8000-000000000002';

  IF v_count <> 8 THEN
    RAISE EXCEPTION 'expected exactly eight AI role rows after owner/admin/staff calls; got %', v_count;
  END IF;
END
$definition_and_final_state$;

ROLLBACK;
