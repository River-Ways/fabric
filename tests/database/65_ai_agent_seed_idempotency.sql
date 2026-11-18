-- AI agent role seeding: tenant authorization and idempotency.
-- Run only against a disposable PostgreSQL 15/17 test database after migrations:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/65_ai_agent_seed_idempotency.sql
--
-- The fixture is transactional and rolls back. No production database is used.

BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('11111111-1111-1111-1111-111111111111', 'ai-owner-a@seed-test.invalid'),
  ('22222222-2222-2222-2222-222222222222', 'ai-admin-a@seed-test.invalid'),
  ('33333333-3333-3333-3333-333333333333', 'ai-staff-a@seed-test.invalid'),
  ('44444444-4444-4444-4444-444444444444', 'ai-owner-b@seed-test.invalid'),
  ('55555555-5555-5555-5555-555555555555', 'ai-outsider@seed-test.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.organizations (id, name) VALUES
  ('aaa00000-0000-0000-0000-000000000002', 'AI Seed Test Org A'),
  ('bbb00000-0000-0000-0000-000000000002', 'AI Seed Test Org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02', 'AI Seed Test Business A', 'aaa00000-0000-0000-0000-000000000002'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbb02', 'AI Seed Test Business B', 'bbb00000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind) VALUES
  ('aa000000-0000-0000-0000-000000000011', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02', '11111111-1111-1111-1111-111111111111', 'AI Seed Owner A', 'ai-owner-a@seed-test.invalid', 'owner', 'owner'),
  ('aa000000-0000-0000-0000-000000000012', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02', '22222222-2222-2222-2222-222222222222', 'AI Seed Admin A', 'ai-admin-a@seed-test.invalid', 'admin', 'staff'),
  ('aa000000-0000-0000-0000-000000000013', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02', '33333333-3333-3333-3333-333333333333', 'AI Seed Staff A', 'ai-staff-a@seed-test.invalid', 'staff', 'staff'),
  ('bb000000-0000-0000-0000-000000000011', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbb02', '44444444-4444-4444-4444-444444444444', 'AI Seed Owner B', 'ai-owner-b@seed-test.invalid', 'owner', 'owner')
ON CONFLICT (id) DO NOTHING;

-- Owner A and admin A can seed their own business. A second call must not
-- create duplicate roles; the unique index is the concurrency-safe invariant.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}',
  true
);
SELECT public.seed_ai_roles('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02'::uuid);

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}',
  true
);
SELECT public.seed_ai_roles('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02'::uuid);
RESET ROLE;

DO $owner_admin_idempotency$
DECLARE
  v_total bigint;
  v_roles bigint;
  v_operator bigint;
BEGIN
  SELECT count(*), count(DISTINCT role),
         count(*) FILTER (WHERE role = 'operator' AND can_execute AND requires_human_review)
    INTO v_total, v_roles, v_operator
    FROM public.ai_agents
   WHERE business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02'::uuid;

  IF v_total <> 8 OR v_roles <> 8 OR v_operator <> 1 THEN
    RAISE EXCEPTION
      'TEST FAIL: owner/admin seed must produce exactly eight canonical roles once (rows %, distinct %, operator %)',
      v_total, v_roles, v_operator;
  END IF;
END
$owner_admin_idempotency$;

-- The invariant is enforced by a real unique index, not just by the RPC's
-- conflict handler.
DO $unique_index_negative_control$
BEGIN
  BEGIN
    INSERT INTO public.ai_agents
      (business_id, role, name, can_execute, requires_human_review)
    VALUES
      ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02'::uuid, 'observer',
       'Duplicate Observer', false, true);
    RAISE EXCEPTION 'TEST FAIL: duplicate business/role row was accepted';
  EXCEPTION WHEN unique_violation THEN
    NULL;
  END;
END
$unique_index_negative_control$;

-- A regular staff member of the same business cannot seed privileged roles.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"33333333-3333-3333-3333-333333333333","role":"authenticated"}',
  true
);
DO $staff_denied$
BEGIN
  BEGIN
    PERFORM public.seed_ai_roles('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02'::uuid);
    RAISE EXCEPTION 'TEST FAIL: regular staff seeded AI roles';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
END
$staff_denied$;

-- An owner of Business B cannot seed Business A.
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"44444444-4444-4444-4444-444444444444","role":"authenticated"}',
  true
);
DO $cross_business_denied$
BEGIN
  BEGIN
    PERFORM public.seed_ai_roles('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02'::uuid);
    RAISE EXCEPTION 'TEST FAIL: Business B owner seeded Business A';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
END
$cross_business_denied$;

-- A non-member cannot seed either business.
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"55555555-5555-5555-5555-555555555555","role":"authenticated"}',
  true
);
DO $nonmember_denied$
BEGIN
  BEGIN
    PERFORM public.seed_ai_roles('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaa02'::uuid);
    RAISE EXCEPTION 'TEST FAIL: non-member seeded AI roles';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
END
$nonmember_denied$;
RESET ROLE;

-- Trusted service_role retains the server-side seed path for Business B.
SET LOCAL ROLE service_role;
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);
SELECT public.seed_ai_roles('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbb02'::uuid);
RESET ROLE;

DO $service_role_seed$
DECLARE
  v_total bigint;
  v_roles bigint;
BEGIN
  SELECT count(*), count(DISTINCT role)
    INTO v_total, v_roles
    FROM public.ai_agents
   WHERE business_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbb02'::uuid;

  IF v_total <> 8 OR v_roles <> 8 THEN
    RAISE EXCEPTION 'TEST FAIL: service_role seed expected eight unique roles; rows %, distinct %',
      v_total, v_roles;
  END IF;
END
$service_role_seed$;

ROLLBACK;
