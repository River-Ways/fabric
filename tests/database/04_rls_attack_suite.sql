-- ============================================
-- RLS Attack Test Suite (plain SQL — no pgTAP dependency)
-- ============================================
-- Section 1 (Foundation) of the master readiness checklist:
--   "Automated tests proving: User A in Business A cannot read/write
--    Business B's data through any table, RPC, storage bucket, or analytics
--    query — not just the ones someone thought to test manually."
--
-- This is the automated attack suite. It sets up two tenants (Business A +
-- Business B, each with an owner) and, acting AS each user, attempts to:
--   1. READ Business B's rows from Business A's session (must see 0).
--   2. WRITE a row into Business B's scope from Business A's session
--      (must fail or be scoped to A).
--   3. Cross-call a SECURITY DEFINER RPC with another business's id
--      (the per-business RPCs must guard on membership).
--
-- It runs against a real Supabase (where auth.uid() reads the JWT) and
-- against the CI shim (where auth.uid() reads the settable GUC). The
-- set_config() calls below work in both because the shim's auth.uid() reads
-- the same GUC Supabase reads in production.
--
-- RLS only applies to non-superuser, non-owner sessions, so after seeding
-- (as the table owner) the suite switches to the `authenticated` role with
-- SET LOCAL ROLE — the same role Supabase API requests run as.
--
-- Assertions use plain-SQL helpers that RAISE EXCEPTION on failure, so
-- running with `psql -v ON_ERROR_STOP=1` fails the step on any violation.
--
-- Run on a live/test DB with migrations applied:
--   psql "$DB_URL" -f tests/database/ci_shim.sql  # CI only; skip on Supabase
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/04_rls_attack_suite.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

-- ------------------------------------------------------------------
-- Helpers
-- ------------------------------------------------------------------

-- Impersonate a user by setting the JWT claims GUC. The CI shim's auth.uid()
-- reads request.jwt.claims->'sub'; on real Supabase pgTAP impersonation uses
-- the same mechanism.
CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text,
    false);
$$;

-- Assert the single-column result set of p_query equals p_expected.
CREATE OR REPLACE FUNCTION tests.assert_results_eq(
  p_query text, p_expected text[], p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_actual text[];
BEGIN
  EXECUTE format('SELECT array_agg((x)::text) FROM (%s) AS q(x)', p_query)
    INTO v_actual;
  IF v_actual IS NOT DISTINCT FROM p_expected THEN
    RAISE NOTICE 'ok - %', p_description;
  ELSE
    RAISE EXCEPTION 'FAIL - % (expected %, got %)', p_description, p_expected, v_actual;
  END IF;
END $$;

-- Assert the single-column result set of p_query does NOT equal p_unexpected.
CREATE OR REPLACE FUNCTION tests.assert_results_ne(
  p_query text, p_unexpected text, p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_actual text;
BEGIN
  EXECUTE format('SELECT (x)::text FROM (%s) AS q(x) LIMIT 1', p_query)
    INTO v_actual;
  IF v_actual IS DISTINCT FROM p_unexpected THEN
    RAISE NOTICE 'ok - %', p_description;
  ELSE
    RAISE EXCEPTION 'FAIL - % (must not equal %, got %)', p_description, p_unexpected, v_actual;
  END IF;
END $$;

-- Attempt a write that MUST be blocked (RLS/constraint). Never raises.
CREATE OR REPLACE FUNCTION tests.attempt_write(p_sql text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE p_sql;
  RAISE NOTICE 'write unexpectedly succeeded (assertion is the read-back below)';
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'write blocked as expected: %', SQLERRM;
END $$;

-- Anonymous callers must not read billing rows. Treat either a table privilege
-- denial or an RLS-filtered empty result as a successful negative control.
CREATE OR REPLACE FUNCTION tests.assert_anon_cannot_read(p_query text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE
  v_count bigint;
BEGIN
  EXECUTE p_query INTO v_count;
  IF COALESCE(v_count, 0) = 0 THEN
    RAISE NOTICE 'ok - %', p_description;
  ELSE
    RAISE EXCEPTION 'FAIL - % (anonymous caller read % rows)', p_description, v_count;
  END IF;
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'ok - % (SELECT privilege denied)', p_description;
END $$;

-- RPCs that fail closed by raising (raise_exception / P0001) must be asserted
-- as a denial. Any other error is a genuine regression and is left to
-- propagate, so this cannot hide a broken function behind a passing test.
CREATE OR REPLACE FUNCTION tests.assert_denied(p_query text, p_description text)
RETURNS void LANGUAGE plpgsql AS $assert_denied$
DECLARE
  v_count bigint;
  v_denied boolean := false;
BEGIN
  -- Keep the expected-error handler around the dynamic query only. The
  -- assertion failure below must remain outside it, or P0001 would be
  -- swallowed and an actually-readable row would falsely pass.
  BEGIN
    EXECUTE p_query INTO v_count;
    v_denied := COALESCE(v_count, 0) = 0;
  EXCEPTION
    WHEN insufficient_privilege OR raise_exception THEN
      v_denied := true;
  END;

  IF v_denied THEN
    RAISE NOTICE 'ok - % (denied)', p_description;
  ELSE
    RAISE EXCEPTION 'FAIL - % (caller read % rows)', p_description, v_count;
  END IF;
END $assert_denied$;

GRANT USAGE ON SCHEMA tests TO authenticated, anon;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;
GRANT EXECUTE ON FUNCTION tests.assert_anon_cannot_read(text, text) TO anon;

-- ------------------------------------------------------------------
-- SETUP: two tenants, two owner users, two staff rows.
-- Deterministic UUIDs so the test is reproducible.
-- Runs as the connection owner (superuser): bypasses RLS for seeding.
-- ------------------------------------------------------------------
DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  -- Seed fixtures directly: temporarily disable only the current
  -- business-created side-effect triggers. Trigger names changed during the
  -- schema evolution; discover them instead of hard-coding a retired name.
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
    ('11111111-1111-1111-1111-111111111111', 'owner-a@biz-a.test'),
    ('22222222-2222-2222-2222-222222222222', 'owner-b@biz-b.test'),
    ('33333333-3333-3333-3333-333333333333', 'staff-a@biz-a.test'),
    ('44444444-4444-4444-4444-444444444444', 'inactive-a@biz-a.test'),
    ('55555555-5555-5555-5555-555555555555', 'nonmember@no-business.test')
  ON CONFLICT (id) DO NOTHING;

  -- Organizations first (businesses.organization_id is NOT NULL after the
  -- org-hierarchy migration).
  INSERT INTO public.organizations (id, name) VALUES
    ('aaa00000-0000-0000-0000-000000000001', 'Org A Test'),
    ('bbb00000-0000-0000-0000-000000000001', 'Org B Test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Business A Test', 'aaa00000-0000-0000-0000-000000000001'),
    ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Business B Test', 'bbb00000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind)
  VALUES
    ('aa000000-0000-0000-0000-000000000001', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'Owner A', 'owner-a@biz-a.test', 'owner', 'owner'),
    ('bb000000-0000-0000-0000-000000000001', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '22222222-2222-2222-2222-222222222222', 'Owner B', 'owner-b@biz-b.test', 'owner', 'owner'),
    ('aa000000-0000-0000-0000-000000000003', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', 'Staff A', 'staff-a@biz-a.test', 'staff', 'staff'),
    ('aa000000-0000-0000-0000-000000000004', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444', 'Inactive Staff A', 'inactive-a@biz-a.test', 'staff', 'staff')
  ON CONFLICT (id) DO NOTHING;

  -- Billing regression fixtures: one row per tenant in each financial table.
  -- The third identity belongs to Business A but is deliberately deactivated
  -- below; it must not retain access merely because its staff row still exists.
  UPDATE public.staff
     SET active = false, is_active = false
   WHERE user_id = '44444444-4444-4444-4444-444444444444'
     AND business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

  -- status 'paused' keeps sync_entitlement_from_subscription() out of its
  -- active branch; this group asserts read policies, not the entitlement sync.
  INSERT INTO public.business_subscriptions
    (id, business_id, plan_code, plan_name, status)
  VALUES
    ('51000000-0000-0000-0000-000000000001', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'starter', 'Starter A', 'paused'),
    ('52000000-0000-0000-0000-000000000001', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'starter', 'Starter B', 'paused')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.subscription_payments
    (id, business_id, amount_cents)
  VALUES
    ('51000000-0000-0000-0000-000000000002', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 1000),
    ('52000000-0000-0000-0000-000000000002', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 2000)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.subscription_invoices
    (id, business_id, invoice_number, amount_cents)
  VALUES
    ('51000000-0000-0000-0000-000000000003', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'TEST-A-001', 1000),
    ('52000000-0000-0000-0000-000000000003', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'TEST-B-001', 2000)
  ON CONFLICT (id) DO NOTHING;

  -- Seed rows in both scopes (superuser: bypasses RLS).
  INSERT INTO public.deals (id, business_id, title, stage, owner_id)
  VALUES ('dddd0001-0000-0000-0000-000000000001',
          'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
          'Business B secret deal', 'prospect', 'bb000000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.deals (id, business_id, title, stage, owner_id)
  VALUES ('dddd000a-0000-0000-0000-000000000001',
          'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
          'Business A own deal', 'prospect',
          'aa000000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.contacts (id, business_id, name, full_name, email)
  VALUES ('cccc0001-0000-0000-0000-000000000001',
          'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
          'Business B secret contact', 'Business B secret contact', 'b@biz-b.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.invoices (id, business_id, invoice_number, client_name, client_email, total, status, issue_date)
  VALUES ('11110001-0000-0000-0000-0000000000ff',
          'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
          'INV-B-001', 'Business B Client', 'b@biz-b.test', 1000, 'draft', CURRENT_DATE)
  ON CONFLICT (id) DO NOTHING;

  -- Reports queries tasks and invoice-linked payments too, so both must be
  -- under the same tenant boundary as deals/contacts/invoices.
  INSERT INTO public.tasks (id, business_id, title, status, created_by)
  VALUES ('7a5c0001-0000-0000-0000-000000000001',
          'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
          'Business B secret task', 'todo',
          'bb000000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.payments (id, business_id, amount, payment_type, reference, invoice_id, date)
  VALUES ('7a5c0002-0000-0000-0000-000000000001',
          'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
          1000, 'receive', 'PAY-B-001',
          '11110001-0000-0000-0000-0000000000ff', CURRENT_DATE)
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
END $fixture$;

-- ------------------------------------------------------------------
-- TEST GROUP 0: invariant — every business-scoped table must have RLS
-- enabled. Without RLS, any authenticated user can read and write every
-- business's rows. Runs as the connection owner (before switching roles) so
-- it can inspect pg_class. This caught `recognition` (created after the 072
-- backfill's guarded block had already run) and `business_health_scores`.
-- ------------------------------------------------------------------
DO $rls_invariant$
DECLARE
  v_offenders text;
BEGIN
  SELECT string_agg(c.relname, ', ' ORDER BY c.relname)
    INTO v_offenders
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind = 'r'
    AND c.relrowsecurity = false
    AND EXISTS (
      SELECT 1 FROM information_schema.columns col
      WHERE col.table_schema = 'public'
        AND col.table_name = c.relname
        AND col.column_name = 'business_id'
    );
  IF v_offenders IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: business-scoped tables without RLS: %', v_offenders;
  END IF;
  RAISE NOTICE 'TEST GROUP 0 PASS: every business-scoped table has RLS enabled';
END $rls_invariant$;

-- ------------------------------------------------------------------
-- From here on, act as the `authenticated` role (RLS enforced).
-- ------------------------------------------------------------------

-- TEST GROUP 0B: anonymous callers cannot read subscription, payment or invoice
-- rows. A missing table grant or an RLS-filtered zero-row result both deny access.
SELECT set_config('request.jwt.claims', '{}', false);
SET LOCAL ROLE anon;
SELECT tests.assert_anon_cannot_read(
  'SELECT count(*) FROM public.business_subscriptions',
  'anonymous caller cannot read business subscriptions'
);
SELECT tests.assert_anon_cannot_read(
  'SELECT count(*) FROM public.subscription_payments',
  'anonymous caller cannot read subscription payments'
);
SELECT tests.assert_anon_cannot_read(
  'SELECT count(*) FROM public.subscription_invoices',
  'anonymous caller cannot read subscription invoices'
);
SELECT tests.assert_anon_cannot_read(
  'SELECT count(*) FROM (SELECT public.get_business_subscription(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'') AS subscription) q WHERE (q.subscription).id IS NOT NULL',
  'anonymous caller cannot read subscription through guarded RPC'
);

RESET ROLE;
SET LOCAL ROLE authenticated;

-- TEST GROUP 1: cross-tenant READ on core business tables.
-- Acting as Owner A, every row scoped to Business B must be invisible.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.deals WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'Owner A cannot read Business B deals (RLS hides them)'
);

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.contacts WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'Owner A cannot read Business B contacts'
);

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.invoices WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'Owner A cannot read Business B invoices'
);

-- tasks and payments are the other tables the Reports page aggregates by
-- business_id; both must hide the other tenant just as deals/invoices do.
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.tasks WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'Owner A cannot read Business B tasks'
);

SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.payments WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'Owner A cannot read Business B payments'
);

-- TEST GROUP 1B: billing reads require active membership, not a stale
-- staff.user_id link. Owner A can read only A's subscription, payments and
-- invoices. The deactivated staff identity in the same business must read
-- none of those rows. These assertions run as authenticated (RLS enforced).
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SELECT tests.assert_results_eq(
  'SELECT id FROM public.business_subscriptions WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['51000000-0000-0000-0000-000000000001'],
  'active owner reads own business subscription'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.business_subscriptions WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'active owner cannot read another business subscription'
);
SELECT tests.assert_results_eq(
  'SELECT (public.get_business_subscription(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')).id',
  ARRAY['51000000-0000-0000-0000-000000000001'],
  'active owner reads own subscription through guarded RPC'
);
SELECT tests.assert_denied(
  'SELECT count(*) FROM (SELECT public.get_business_subscription(''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'') AS subscription) q WHERE (q.subscription).id IS NOT NULL',
  'active owner cannot read another business subscription through guarded RPC'
);
SELECT tests.assert_results_eq(
  'SELECT id FROM public.subscription_payments WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['51000000-0000-0000-0000-000000000002'],
  'active owner reads own subscription payment'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_payments WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'active owner cannot read another business subscription payment'
);
SELECT tests.assert_results_eq(
  'SELECT id FROM public.subscription_invoices WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['51000000-0000-0000-0000-000000000003'],
  'active owner reads own subscription invoice'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_invoices WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'active owner cannot read another business subscription invoice'
);

-- Positive control: an active non-owner staff member retains the same
-- business-scoped billing read access as the legacy policy intended.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.business_subscriptions WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['1'],
  'active staff reads own business subscription'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_payments WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['1'],
  'active staff reads own subscription payment'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_invoices WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['1'],
  'active staff reads own subscription invoice'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.business_subscriptions WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'active staff cannot read another business subscription'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_payments WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'active staff cannot read another business subscription payment'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_invoices WHERE business_id = ''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb''',
  ARRAY['0'],
  'active staff cannot read another business subscription invoice'
);

SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.business_subscriptions WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['0'],
  'deactivated staff cannot read business subscriptions'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_payments WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['0'],
  'deactivated staff cannot read subscription payments'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_invoices WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['0'],
  'deactivated staff cannot read subscription invoices'
);
SELECT tests.assert_denied(
  'SELECT count(*) FROM (SELECT public.get_business_subscription(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'') AS subscription) q WHERE (q.subscription).id IS NOT NULL',
  'deactivated staff cannot read subscription through guarded RPC'
);

-- The identity resolver checks both legacy activity flags. Bypass the
-- synchronization trigger briefly to prove either stale/inconsistent flag
-- being false still denies every billing read.
RESET ROLE;
ALTER TABLE public.staff DISABLE TRIGGER USER;
UPDATE public.staff
   SET active = true, is_active = false
 WHERE user_id = '44444444-4444-4444-4444-444444444444'
   AND business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
ALTER TABLE public.staff ENABLE TRIGGER USER;
SET LOCAL ROLE authenticated;
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.business_subscriptions',
  ARRAY['0'],
  'is_active false blocks billing subscription reads when active is true'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_payments',
  ARRAY['0'],
  'is_active false blocks billing payment reads when active is true'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_invoices',
  ARRAY['0'],
  'is_active false blocks billing invoice reads when active is true'
);

RESET ROLE;
ALTER TABLE public.staff DISABLE TRIGGER USER;
UPDATE public.staff
   SET active = false, is_active = true
 WHERE user_id = '44444444-4444-4444-4444-444444444444'
   AND business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
ALTER TABLE public.staff ENABLE TRIGGER USER;
SET LOCAL ROLE authenticated;
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.business_subscriptions',
  ARRAY['0'],
  'active false blocks billing subscription reads when is_active is true'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_payments',
  ARRAY['0'],
  'active false blocks billing payment reads when is_active is true'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_invoices',
  ARRAY['0'],
  'active false blocks billing invoice reads when is_active is true'
);

-- A valid authenticated user with no staff membership in any business must
-- receive the same denial as an offboarded member.
SELECT tests.set_user('55555555-5555-5555-5555-555555555555');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.business_subscriptions',
  ARRAY['0'],
  'authenticated non-member cannot read any business subscriptions'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_payments',
  ARRAY['0'],
  'authenticated non-member cannot read any subscription payments'
);
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.subscription_invoices',
  ARRAY['0'],
  'authenticated non-member cannot read any subscription invoices'
);
SELECT tests.assert_denied(
  'SELECT count(*) FROM (SELECT public.get_business_subscription(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'') AS subscription) q WHERE (q.subscription).id IS NOT NULL',
  'authenticated non-member cannot read subscription through guarded RPC'
);

-- Restore the active owner identity so later attack groups retain their
-- original cross-tenant and role-authorization preconditions.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');

-- TEST GROUP 2: cross-tenant WRITE must be blocked.
SELECT tests.attempt_write(
  'INSERT INTO public.deals (business_id, title, stage, owner_id)
   VALUES (''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'',
           ''A tried to write into B'', ''prospect'',
           ''aa000000-0000-0000-0000-000000000001'')'
);

-- Read-back as Owner B: A's injected row must not exist in B's scope.
SELECT tests.set_user('22222222-2222-2222-2222-222222222222');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.deals WHERE title = ''A tried to write into B''',
  ARRAY['0'],
  'Owner A could not inject a deal into Business B scope (write blocked)'
);

-- TEST GROUP 3: SECURITY DEFINER RPC membership guard — cross-business access
-- must be denied. Group 3 accepts both acceptable behaviors: a hard raise, or
-- a legacy soft-deny `{authorized: false}` result that callers must check.
DO $$
DECLARE
  v_hard_denied BOOLEAN := false;
  v_soft        jsonb;
  v_ok          BOOLEAN;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','11111111-1111-1111-1111-111111111111','role','authenticated')::text,false);

  -- automation_health — legacy soft-deny result.
  BEGIN
    SELECT public.automation_health('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb') INTO v_soft;
  EXCEPTION WHEN OTHERS THEN v_hard_denied := true; END;
  IF v_hard_denied IS DISTINCT FROM true AND (v_soft->'authorized')::boolean IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant automation_health allowed';
  END IF;

  -- owner_intelligence — legacy soft-deny result.
  v_soft := NULL;
  v_hard_denied := false;
  BEGIN
    SELECT public.owner_intelligence('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb') INTO v_soft;
  EXCEPTION WHEN OTHERS THEN v_hard_denied := true; END;
  IF v_hard_denied IS DISTINCT FROM true AND (v_soft->'authorized')::boolean IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant owner_intelligence allowed';
  END IF;

  RAISE NOTICE 'TEST GROUP 3 PASS: cross-tenant RPC denied by hard or soft guard';
END $$;

-- TEST GROUP 4: positive control — each owner sees their OWN data.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.deals WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'' AND title = ''Business A own deal''',
  ARRAY['1'],
  'Owner A can read their own deals (positive control)'
);

-- TEST GROUP 4B: prove a record created by User A cannot be read, updated,
-- or deleted by User B from another organization. A row-count check matters:
-- RLS often hides a foreign row instead of returning HTTP 403 from SQL.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
INSERT INTO public.deals (id, business_id, title, stage, owner_id)
VALUES ('dddd000c-0000-0000-0000-000000000001',
        'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
        'User A isolation probe', 'prospect',
        'aa000000-0000-0000-0000-000000000001');

SELECT tests.set_user('22222222-2222-2222-2222-222222222222');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.deals WHERE id = ''dddd000c-0000-0000-0000-000000000001''',
  ARRAY['0'],
  'User B cannot read a record created by User A'
);

DO $isolation$
DECLARE
  v_rows integer;
  v_blocked boolean;
BEGIN
  v_blocked := false;
  BEGIN
    UPDATE public.deals
       SET title = 'User B changed User A record'
     WHERE id = 'dddd000c-0000-0000-0000-000000000001';
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    v_blocked := (v_rows = 0);
  EXCEPTION WHEN insufficient_privilege OR check_violation THEN
    v_blocked := true;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'TEST FAIL: User B updated User A record';
  END IF;

  v_blocked := false;
  BEGIN
    DELETE FROM public.deals
     WHERE id = 'dddd000c-0000-0000-0000-000000000001';
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    v_blocked := (v_rows = 0);
  EXCEPTION WHEN insufficient_privilege OR check_violation THEN
    v_blocked := true;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'TEST FAIL: User B deleted User A record';
  END IF;

  RAISE NOTICE 'TEST GROUP 4B PASS: cross-tenant read/update/delete blocked';
END $isolation$;

SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.deals WHERE id = ''dddd000c-0000-0000-0000-000000000001'' AND title = ''User A isolation probe''',
  ARRAY['1'],
  'User A record remains unchanged after User B update/delete attempts'
);

SELECT tests.set_user('22222222-2222-2222-2222-222222222222');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.deals WHERE business_id = ''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa''',
  ARRAY['0'],
  'Owner B cannot read Business A deals (symmetric isolation)'
);

-- TEST GROUP 5: Level-2 role authorization on sensitive SECURITY DEFINER RPCs.
-- Membership closes the tenant boundary; the zz closure of Layer 2/4 must also
-- gate sensitive mutating RPCs (cancel_subscription, compensation_review
-- recommendation) to owner/admin within the business, and must reject revoked
-- service-role-only internals (broadcast_notification).
DO $$
BEGIN IF EXISTS (SELECT 1 FROM public.staff
                 WHERE business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
                   AND user_id = '33333333-3333-3333-3333-333333333333'
                   AND role = 'staff') THEN
  DECLARE
    v_denied BOOLEAN := false;
    v_ok     BOOLEAN := false;
  BEGIN
    -- staff role in business A must be denied owner/admin-only RPCs.
    PERFORM set_config('request.jwt.claims',
      json_build_object('sub','33333333-3333-3333-3333-333333333333','role','authenticated')::text,false);
    BEGIN
      PERFORM public.cancel_subscription('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
    EXCEPTION WHEN OTHERS THEN v_denied := true; END;
    IF NOT v_denied THEN RAISE EXCEPTION 'TEST FAIL: staff role could cancel_subscription (role guard missing)'; END IF;

    v_denied := false;
    BEGIN
      PERFORM public.compensation_review_recommendation('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
    EXCEPTION WHEN OTHERS THEN v_denied := true; END;
    IF NOT v_denied THEN RAISE EXCEPTION 'TEST FAIL: staff role could run compensation review (role guard missing)'; END IF;

    -- revoked internals: authenticate caller must not even reach body.
    v_denied := false;
    BEGIN
      PERFORM public.broadcast_notification('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa','notify','x','y','{}'::jsonb);
    EXCEPTION WHEN OTHERS THEN v_denied := true; END;
    IF NOT v_denied THEN RAISE EXCEPTION 'TEST FAIL: staff role executed broadcast_notification (revoke failed)'; END IF;

    -- owner role allows owner/admin-only RPCs (positive control).
    PERFORM set_config('request.jwt.claims',
      json_build_object('sub','11111111-1111-1111-1111-111111111111','role','authenticated')::text,false);
    v_ok := true;
    BEGIN
      PERFORM public.cancel_subscription('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
    EXCEPTION WHEN OTHERS THEN v_ok := false; END;
    IF NOT v_ok THEN RAISE EXCEPTION 'TEST FAIL: owner denied cancel_subscription on own business'; END IF;

    RAISE NOTICE 'TEST GROUP 5 PASS: role authorization guards hold';
  END;
END IF; END $$;

-- ------------------------------------------------------------------
-- CLEANUP: back to the owner role, remove test rows, roll the whole
-- transaction back so the suite is re-runnable and leaves no residue.
-- ------------------------------------------------------------------
RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);
DELETE FROM public.deals WHERE id IN (
  'dddd0001-0000-0000-0000-000000000001',
  'dddd000a-0000-0000-0000-000000000001',
  'dddd000c-0000-0000-0000-000000000001'
);
DELETE FROM public.contacts WHERE id = 'cccc0001-0000-0000-0000-000000000001';
DELETE FROM public.payments WHERE id = '7a5c0002-0000-0000-0000-000000000001';
DELETE FROM public.tasks WHERE id = '7a5c0001-0000-0000-0000-000000000001';
DELETE FROM public.invoices WHERE id = '11110001-0000-0000-0000-0000000000ff';

ROLLBACK;
