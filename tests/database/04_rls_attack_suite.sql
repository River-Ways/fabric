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
-- RLS only applies to non-superuser, non-owner sessions. The suite uses
-- SET SESSION AUTHORIZATION authenticated for client activity, not merely
-- SET ROLE: the staff identity guard deliberately trusts session_user only
-- for database-owner maintenance, so SET ROLE alone would leave session_user
-- as postgres and accidentally bypass the guard.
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

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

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
    ('44444444-4444-4444-4444-444444444444', 'manager-a@biz-a.test'),
    ('55555555-5555-5555-5555-555555555555', 'new-staff@biz-a.test'),
    ('77777777-7777-7777-7777-777777777777', 'demoted-inviter-test@biz-a.test'),
    ('99999999-9999-9999-9999-999999999999', 'river-ways-admin@avenize.test')
  ON CONFLICT (id) DO NOTHING;

  -- The River Ways operator is seeded only in the authoritative allowlist.
  INSERT INTO public.riverways_admins (email, added_by)
  VALUES ('river-ways-admin@avenize.test', 'rls-attack-suite')
  ON CONFLICT (email) DO NOTHING;

  -- Deliberately seed a customer into the retired email allowlist. The
  -- unified platform gate must still deny this business owner.
  INSERT INTO public.platform_admins (email, label)
  VALUES ('owner-a@biz-a.test', 'legacy-only regression fixture')
  ON CONFLICT (email) DO NOTHING;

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
    ('aa000000-0000-0000-0000-000000000004', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444', 'Manager A', 'manager-a@biz-a.test', 'manager', 'staff')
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

-- Positive control: the canonical first-owner onboarding RPC must remain
-- compatible with the staff identity trigger. The trigger accepts this row
-- only because the same transaction created the founder's organization and
-- active group_owner membership.
INSERT INTO auth.users (id, email)
VALUES ('88888888-8888-8888-8888-888888888888', 'first-owner-bootstrap@avenize.test')
ON CONFLICT (id) DO NOTHING;
SET SESSION AUTHORIZATION authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '88888888-8888-8888-8888-888888888888',
    'role', 'authenticated',
    'email', 'first-owner-bootstrap@avenize.test'
  )::text,
  false
);
SELECT * FROM public.create_business_and_owner(
  'First Owner Bootstrap Regression',
  'services',
  'Bootstrap Owner',
  'Owner'
);
RESET SESSION AUTHORIZATION;
SELECT tests.assert_results_eq(
  $q$SELECT count(*)::text
      FROM public.staff s
      JOIN public.businesses b ON b.id = s.business_id
      JOIN public.organization_memberships om
        ON om.organization_id = b.organization_id
       AND om.user_id = s.user_id
     WHERE s.user_id = '88888888-8888-8888-8888-888888888888'
       AND s.role = 'owner'
       AND s.member_kind = 'owner'
       AND om.role = 'group_owner'
       AND om.is_active IS TRUE$q$,
  ARRAY['1'],
  'canonical first-owner onboarding remains authorized by same-transaction group_owner membership'
);

-- Legacy bootstrap signature remains compatible but delegates to the canonical
-- owner path instead of performing a second direct staff INSERT.
INSERT INTO auth.users (id, email)
VALUES ('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', 'legacy-bootstrap@avenize.test')
ON CONFLICT (id) DO NOTHING;
SET SESSION AUTHORIZATION authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee',
    'role', 'authenticated',
    'email', 'legacy-bootstrap@avenize.test'
  )::text,
  false
);
DO $legacy_bootstrap_identity_spoof$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM * FROM public.bootstrap_business(
      'Wrong User Bootstrap',
      'Wrong User',
      '88888888-8888-8888-8888-888888888888'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: legacy bootstrap accepted a caller-supplied different user_id';
  END IF;
END;
$legacy_bootstrap_identity_spoof$;
SELECT * FROM public.bootstrap_business(
  'Legacy Bootstrap Regression',
  'Legacy Bootstrap Owner',
  'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee'
);
RESET SESSION AUTHORIZATION;
SELECT tests.assert_results_eq(
  $q$SELECT (
    NOT has_function_privilege('anon', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE')
    AND has_function_privilege('authenticated', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE')
  )::text$q$,
  ARRAY['true'],
  'legacy bootstrap RPC is authenticated-only'
);
SELECT tests.assert_results_eq(
  $q$SELECT count(*)::text
      FROM public.staff s
      JOIN public.businesses b ON b.id = s.business_id
      JOIN public.organization_memberships om
        ON om.organization_id = b.organization_id
       AND om.user_id = s.user_id
     WHERE s.user_id = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee'
       AND s.role = 'owner'
       AND s.member_kind = 'owner'
       AND om.role = 'group_owner'
       AND om.is_active IS TRUE$q$,
  ARRAY['1'],
  'legacy bootstrap delegates to canonical same-transaction owner onboarding'
);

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
SET SESSION AUTHORIZATION authenticated;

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

-- TEST GROUP 6: staff role and tenant identity escalation.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.attempt_write($q$
  UPDATE public.staff SET role = 'owner', member_kind = 'owner'
  WHERE id = 'aa000000-0000-0000-0000-000000000003'
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT role FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['staff'], 'Staff cannot self-promote to owner'
);
SELECT tests.attempt_write($q$
  UPDATE public.staff SET business_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
  WHERE id = 'aa000000-0000-0000-0000-000000000003'
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT business_id::text FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'], 'Staff cannot reassign their own business'
);
SELECT tests.attempt_write($q$
  UPDATE public.staff SET user_id = '22222222-2222-2222-2222-222222222222'
  WHERE id = 'aa000000-0000-0000-0000-000000000003'
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT user_id::text FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['33333333-3333-3333-3333-333333333333'], 'Staff cannot rebind their auth identity'
);
UPDATE public.staff SET full_name = 'Staff A Updated'
WHERE id = 'aa000000-0000-0000-0000-000000000003';
SELECT tests.assert_results_eq(
  $q$SELECT full_name FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['Staff A Updated'], 'Staff can update allowed profile fields'
);

SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.attempt_write($q$
  UPDATE public.staff SET role = 'owner', member_kind = 'owner'
  WHERE id = 'aa000000-0000-0000-0000-000000000003'
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT role FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['staff'], 'Manager cannot promote staff to owner'
);
SELECT tests.attempt_write($q$
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind)
  VALUES ('aa000000-0000-0000-0000-000000000005',
          'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
          '55555555-5555-5555-5555-555555555555',
          'Owner Attempt', 'owner-attempt@biz-a.test', 'owner', 'owner')
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT count(*)::text FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000005'$q$,
  ARRAY['0'], 'Manager cannot create owner staff'
);
SELECT tests.attempt_write($q$
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind)
  VALUES ('aa000000-0000-0000-0000-000000000006',
          'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
          '66666666-6666-6666-6666-666666666666',
          'Manager Attempt', 'manager-attempt@biz-a.test', 'manager', 'staff')
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT count(*)::text FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000006'$q$,
  ARRAY['0'], 'Manager cannot create another manager directly'
);

-- Invite redemption RPC must not be executable by anonymous users.
SELECT tests.assert_results_eq(
  $q$SELECT has_function_privilege('anon', 'public.accept_invite(text,text)', 'EXECUTE')::text$q$,
  ARRAY['false'], 'Anonymous role cannot execute accept_invite'
);
SELECT tests.assert_results_eq(
  $q$SELECT has_function_privilege('authenticated', 'public.accept_invite(text,text)', 'EXECUTE')::text$q$,
  ARRAY['true'], 'Authenticated role can execute accept_invite'
);

-- Reassert the manager identity immediately before testing the privileged
-- invitation path, and prove that the resolved staff row is actually manager.
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_results_eq(
  $q$SELECT auth.uid()::text$q$,
  ARRAY['44444444-4444-4444-4444-444444444444'],
  'Manager invitation test uses manager auth identity'
);
SELECT tests.assert_results_eq(
  $q$SELECT role FROM public.staff WHERE user_id = auth.uid() AND business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'$q$,
  ARRAY['manager'],
  'Manager invitation test resolves manager staff role'
);

-- Admin invitations must be rejected at creation by managers, and at
-- redemption if a legacy/stale invite was created before this guard.
-- Reassert the actor immediately before the SECURITY DEFINER call and fail
-- clearly if this fixture is not the active Business A manager.
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
DO $manager_admin_invite$
DECLARE
  v_denied boolean := false;
BEGIN
  IF auth.uid() IS DISTINCT FROM '44444444-4444-4444-4444-444444444444'::uuid THEN
    RAISE EXCEPTION 'TEST FIXTURE FAIL: expected manager JWT identity before invite authorization test';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.user_id = auth.uid()
       AND s.business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid
       AND s.role = 'manager'
       AND COALESCE(s.is_active, s.active, true)
  ) THEN
    RAISE EXCEPTION 'TEST FIXTURE FAIL: active manager staff row is missing for invite authorization test';
  END IF;
  BEGIN
    PERFORM * FROM public.create_invite(
      'admin-target@biz-a.test', 'admin', 'staff',
      'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 7
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: manager created an admin invitation';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM * FROM public.create_invite(
      'manager-target@biz-a.test', 'manager', 'staff',
      'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 7
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: manager created a manager invitation';
  END IF;
END;
$manager_admin_invite$;

-- Positive control: a different business owner can issue an admin invitation.
SELECT tests.set_user('22222222-2222-2222-2222-222222222222');
DO $owner_admin_invite$
DECLARE
  v_seat_available boolean;
BEGIN
  SELECT p_seat_available INTO v_seat_available
    FROM public.create_invite(
      'new-staff@biz-a.test', 'admin', 'staff',
      'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 7
    );
  IF v_seat_available IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: owner admin invitation positive control did not create an available invite';
  END IF;
END;
$owner_admin_invite$;

-- Inactive owners/admins must not create new invitations. Acceptance-time
-- revalidation is a second line of defense, not a substitute for this check.
RESET SESSION AUTHORIZATION;
SELECT set_config('request.jwt.claims',
  json_build_object('sub','11111111-1111-1111-1111-111111111111','role','authenticated')::text,
  true);
-- Fixture-only state transition: suppress application event triggers so
-- the test can model a previously deactivated owner without emitting an
-- EmployeeExited event from a row that is already being made inactive.
SET session_replication_role = replica;
UPDATE public.staff
   SET is_active = false, active = false
 WHERE id = 'aa000000-0000-0000-0000-000000000001';
SET session_replication_role = origin;
SET SESSION AUTHORIZATION authenticated;
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
DO $inactive_owner_invite$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM * FROM public.create_invite(
      'inactive-owner-target@biz-a.test', 'staff', 'staff',
      'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 7
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: inactive owner created a staff invitation';
  END IF;
END;
$inactive_owner_invite$;
RESET SESSION AUTHORIZATION;
SET session_replication_role = replica;
UPDATE public.staff
   SET is_active = true, active = true
 WHERE id = 'aa000000-0000-0000-0000-000000000001';
SET session_replication_role = origin;

RESET SESSION AUTHORIZATION;
INSERT INTO public.invites (
  business_id, email, role, member_kind, token, created_by, expires_at, used
) VALUES (
  'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
  'new-staff@biz-a.test',
  'admin',
  'staff',
  'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  'aa000000-0000-0000-0000-000000000004',
  now() + interval '1 day',
  false
);
SET SESSION AUTHORIZATION authenticated;
SELECT tests.set_user('55555555-5555-5555-5555-555555555555');
DO $legacy_manager_admin_invite$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM * FROM public.accept_invite(
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      'New Staff'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: invitee redeemed an admin invitation created by a manager';
  END IF;
END;
$legacy_manager_admin_invite$;

-- A legacy manager invitation must also be rejected at redemption. This
-- covers pending invitations created before the final-order role guard.
RESET SESSION AUTHORIZATION;
UPDATE public.invites
   SET role = 'manager'
 WHERE token = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
SET SESSION AUTHORIZATION authenticated;
SELECT tests.set_user('55555555-5555-5555-5555-555555555555');
DO $legacy_manager_manager_invite$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM * FROM public.accept_invite(
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      'New Staff'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: invitee redeemed a manager invitation created by a manager';
  END IF;
END;
$legacy_manager_manager_invite$;

-- A pending privileged invite must stop working if its owner/admin inviter
-- loses that authority before the invitee redeems it. Promote the fixture
-- inviter, create the pending invite, then demote them before redemption.
RESET SESSION AUTHORIZATION;
-- Clear the prior authenticated impersonation before privileged fixture setup.
-- The scope trigger intentionally requires a JWT-free trusted DB context.
SELECT set_config('request.jwt.claims',
  json_build_object('sub','11111111-1111-1111-1111-111111111111','role','authenticated')::text,
  true);
UPDATE public.staff
   SET role = 'admin'
 WHERE id = 'aa000000-0000-0000-0000-000000000003';
INSERT INTO public.invites (
  business_id, email, role, member_kind, token, created_by, expires_at, used
) VALUES (
  'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
  'demoted-inviter-test@biz-a.test',
  'manager',
  'staff',
  'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
  'aa000000-0000-0000-0000-000000000003',
  now() + interval '1 day',
  false
);
UPDATE public.staff
   SET role = 'staff'
 WHERE id = 'aa000000-0000-0000-0000-000000000003';
SELECT set_config('request.jwt.claims', '', true);
SET SESSION AUTHORIZATION authenticated;
SELECT tests.set_user('77777777-7777-7777-7777-777777777777');
DO $demoted_inviter_manager_invite$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM * FROM public.accept_invite(
      'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
      'New Staff'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: invite remained redeemable after inviter lost owner/admin authority';
  END IF;
END;
$demoted_inviter_manager_invite$;

SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
-- Even a business owner may manage roles inside the tenant, but cannot move
-- either another member or their own auth identity into a different tenant.
SELECT tests.attempt_write($q$
  UPDATE public.staff SET business_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
  WHERE id = 'aa000000-0000-0000-0000-000000000003'
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT business_id::text FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'],
  'Business owner cannot transfer a staff identity into another tenant'
);
-- A client can set a custom GUC, but cannot impersonate the SECURITY DEFINER
-- owner required by the invite-only mutation context.
SELECT set_config('app.avenize_staff_invite_verified', 'true', true);
SELECT tests.attempt_write($q$
  UPDATE public.staff SET business_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
  WHERE id = 'aa000000-0000-0000-0000-000000000003'
$q$);
SELECT set_config('app.avenize_staff_invite_verified', '', true);
SELECT tests.assert_results_eq(
  $q$SELECT business_id::text FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'],
  'Client-set invite context cannot bypass staff tenant guard'
);
SELECT tests.attempt_write($q$
  UPDATE public.staff SET business_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
  WHERE id = 'aa000000-0000-0000-0000-000000000001'
$q$);
SELECT tests.assert_results_eq(
  $q$SELECT business_id::text FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000001'$q$,
  ARRAY['aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'],
  'Business owner cannot transfer their own identity into another tenant'
);

-- Anonymous database sessions cannot mutate staff. Exercise this with the
-- actual anon session identity, not session_user=postgres (which is reserved
-- for trusted SQL maintenance and intentionally bypasses the client guard).
RESET SESSION AUTHORIZATION;
SET SESSION AUTHORIZATION anon;
SELECT set_config('request.jwt.claims', json_build_object('role','anon')::text, false);
DO $anonymous_staff_guard$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    UPDATE public.staff
       SET name = name
     WHERE id = 'aa000000-0000-0000-0000-000000000001';
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous session mutated a staff identity';
  END IF;
END;
$anonymous_staff_guard$;
RESET SESSION AUTHORIZATION;
SELECT set_config('request.jwt.claims', '', false);
SET SESSION AUTHORIZATION authenticated;
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');

UPDATE public.staff SET role = 'manager', member_kind = 'staff'
WHERE id = 'aa000000-0000-0000-0000-000000000003';
SELECT tests.assert_results_eq(
  $q$SELECT role FROM public.staff WHERE id = 'aa000000-0000-0000-0000-000000000003'$q$,
  ARRAY['manager'], 'Business owner can assign a business role'
);
-- Restore the fixture role before the following staff-self-escalation cases.
UPDATE public.staff SET role = 'staff', member_kind = 'staff'
 WHERE id = 'aa000000-0000-0000-0000-000000000003';

-- Trusted River Ways service-role operations retain the controlled ability to
-- transfer a membership; customer JWTs cannot assume this role.
RESET SESSION AUTHORIZATION;
SELECT set_config('request.jwt.claims',
  json_build_object('sub','99999999-9999-9999-9999-999999999999','role','service_role')::text,
  false);
SET LOCAL ROLE service_role;
UPDATE public.staff
   SET business_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
 WHERE id = 'aa000000-0000-0000-0000-000000000003';
DO $service_role_positive$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.staff
     WHERE id = 'aa000000-0000-0000-0000-000000000003'
       AND business_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: trusted service_role could not transfer a staff membership';
  END IF;
END;
$service_role_positive$;
UPDATE public.staff
   SET business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
 WHERE id = 'aa000000-0000-0000-0000-000000000003';
RESET ROLE;
SET SESSION AUTHORIZATION authenticated;

-- The River Ways allowlist is the sole platform-admin authority.
SELECT tests.set_user('99999999-9999-9999-9999-999999999999');
SELECT tests.assert_results_eq(
  $q$SELECT public.is_riverways_admin()::text$q$,
  ARRAY['true'], 'Active River Ways operator passes the authoritative admin gate'
);
SELECT tests.assert_results_eq(
  $q$SELECT public.is_platform_admin()::text$q$,
  ARRAY['true'], 'Legacy platform-admin gate delegates to the River Ways authority'
);

-- Even a valid platform operator cannot mutate the legacy email allowlist
-- through the client Data API; provisioning remains service-role only.
SELECT tests.assert_results_eq(
  $q$SELECT has_table_privilege('authenticated', 'public.platform_admins', 'SELECT')::text$q$,
  ARRAY['false'], 'Authenticated operators cannot read the legacy allowlist table'
);
SELECT tests.assert_results_eq(
  $q$SELECT has_table_privilege('authenticated', 'public.platform_admins', 'INSERT')::text$q$,
  ARRAY['false'], 'Authenticated operators cannot add allowlist entries'
);
SELECT tests.assert_results_eq(
  $q$SELECT has_table_privilege('authenticated', 'public.platform_admins', 'UPDATE')::text$q$,
  ARRAY['false'], 'Authenticated operators cannot change allowlist entries'
);
SELECT tests.assert_results_eq(
  $q$SELECT has_table_privilege('authenticated', 'public.platform_admins', 'DELETE')::text$q$,
  ARRAY['false'], 'Authenticated operators cannot delete allowlist entries'
);
SELECT tests.assert_results_eq(
  $q$SELECT (
    NOT has_table_privilege('anon', 'public.platform_admins', 'SELECT')
    AND NOT has_table_privilege('anon', 'public.platform_admins', 'INSERT')
    AND NOT has_table_privilege('anon', 'public.platform_admins', 'UPDATE')
    AND NOT has_table_privilege('anon', 'public.platform_admins', 'DELETE')
  )::text$q$,
  ARRAY['true'], 'Anonymous clients have no legacy allowlist table privileges'
);
SELECT tests.assert_results_eq(
  $q$SELECT (
    has_table_privilege('service_role', 'public.platform_admins', 'SELECT')
    AND has_table_privilege('service_role', 'public.platform_admins', 'INSERT')
    AND has_table_privilege('service_role', 'public.platform_admins', 'UPDATE')
    AND has_table_privilege('service_role', 'public.platform_admins', 'DELETE')
  )::text$q$,
  ARRAY['true'], 'Service role retains controlled allowlist provisioning access'
);

SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SELECT tests.assert_results_eq(
  $q$SELECT public.is_platform_admin()::text$q$,
  ARRAY['false'], 'Business owners are not River Ways platform administrators'
);
SELECT tests.assert_results_eq(
  $q$SELECT has_function_privilege('anon', 'public.is_platform_admin()', 'EXECUTE')::text$q$,
  ARRAY['false'], 'Anonymous users cannot invoke the platform-admin gate'
);
SELECT tests.assert_results_eq(
  $q$SELECT has_function_privilege('authenticated', 'public.is_platform_admin()', 'EXECUTE')::text$q$,
  ARRAY['true'], 'Authenticated sessions can evaluate their own platform-admin status'
);
SELECT tests.attempt_write($q$
  INSERT INTO public.platform_admins (email, label)
  VALUES ('attacker@biz-a.test', 'self-promotion attempt')
$q$);

SELECT 'TEST GROUP 6 PASS: staff identity and River Ways platform-admin boundaries hold' AS result;

-- Exact-invite proof regression: a different SECURITY DEFINER routine must
-- not be able to insert a matching staff identity merely because a pending
-- invitation exists. Only accept_invite may create and consume the transaction
-- proof for the locked invite.
RESET SESSION AUTHORIZATION;
SELECT set_config('request.jwt.claims', '', false);
INSERT INTO auth.users (id, email)
VALUES ('66666666-6666-6666-6666-666666666666', 'proof-invitee@biz-b.test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.invites (
  business_id, email, role, member_kind, token, created_by, expires_at, used
) VALUES (
  'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
  'proof-invitee@biz-b.test',
  'staff',
  'staff',
  'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
  'bb000000-0000-0000-0000-000000000001',
  now() + interval '1 day',
  false
);
CREATE OR REPLACE FUNCTION tests.attempt_unproven_invite_staff_insert(
  p_business_id uuid, p_user_id uuid, p_email text, p_role text, p_member_kind text
) RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, tests
AS $unproven$
BEGIN
  INSERT INTO public.staff (
    business_id, user_id, name, email, role, member_kind
  ) VALUES (
    p_business_id, p_user_id, 'Unproven Invite', p_email, p_role, p_member_kind
  );
END;
$unproven$;
REVOKE ALL ON FUNCTION tests.attempt_unproven_invite_staff_insert(uuid,uuid,text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION tests.attempt_unproven_invite_staff_insert(uuid,uuid,text,text,text) TO authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '66666666-6666-6666-6666-666666666666',
    'role', 'authenticated',
    'email', 'proof-invitee@biz-b.test'
  )::text,
  false
);
RESET SESSION AUTHORIZATION;
SET SESSION AUTHORIZATION authenticated;
DO $unproven_invite_insert$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM tests.attempt_unproven_invite_staff_insert(
      'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
      '66666666-6666-6666-6666-666666666666',
      'proof-invitee@biz-b.test',
      'staff',
      'staff'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: unrelated SECURITY DEFINER insert bypassed exact-invite transaction proof';
  END IF;
END;
$unproven_invite_insert$;

-- A caller-controlled JWT GUC must not impersonate the Postgres service role.
-- auth.jwt() reads request.jwt.claims, so only the actual database role may
-- activate the trusted service-role maintenance bypass.
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '66666666-6666-6666-6666-666666666666',
    'role', 'service_role',
    'email', 'proof-invitee@biz-b.test'
  )::text,
  false
);
DO $service_role_claim_spoof$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM tests.attempt_unproven_invite_staff_insert(
      'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
      '66666666-6666-6666-6666-666666666666',
      'proof-invitee@biz-b.test',
      'staff',
      'staff'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: caller-settable service_role JWT claim bypassed the staff identity guard';
  END IF;
END;
$service_role_claim_spoof$;
-- A SECURITY DEFINER owner must not turn an empty, caller-controlled
-- claims setting into a trusted maintenance session. The session identity
-- remains authenticated while the helper's current_user becomes postgres.
SELECT set_config('request.jwt.claims', '', false);
DO $empty_claims_spoof$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM tests.attempt_unproven_invite_staff_insert(
      'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
      '66666666-6666-6666-6666-666666666666',
      'proof-invitee@biz-b.test',
      'staff',
      'staff'
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: empty caller JWT claims activated trusted maintenance bypass';
  END IF;
END;
$empty_claims_spoof$;
RESET SESSION AUTHORIZATION;
SELECT set_config(
  'request.jwt.claims',
  json_build_object(
    'sub', '66666666-6666-6666-6666-666666666666',
    'role', 'authenticated',
    'email', 'proof-invitee@biz-b.test'
  )::text,
  false
);
SET SESSION AUTHORIZATION authenticated;

SELECT tests.assert_results_eq(
  $q$SELECT used::text FROM public.invites
      WHERE token = 'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd'$q$,
  ARRAY['false'],
  'unproven privileged insert cannot consume or alter the pending invite'
);
SELECT * FROM public.accept_invite(
  'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
  'Proof Invite Positive'
);
DO $invite_replay$
DECLARE
  v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM * FROM public.accept_invite(
      'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
      'Proof Invite Replay'
    );
  EXCEPTION WHEN OTHERS THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: a consumed invitation was redeemed twice';
  END IF;
END;
$invite_replay$;
-- The application role deliberately has no SELECT privilege on the private
-- proof table. Restore the original database session for the internal
-- cleanup check; privilege assertions still test the authenticated role.
RESET SESSION AUTHORIZATION;
RESET ROLE;
SELECT tests.assert_results_eq(
  $q$SELECT count(*)::text FROM public.staff_invite_insert_proofs
      WHERE transaction_id = txid_current()$q$,
  ARRAY['0'],
  'transaction-scoped invite proof is consumed and leaves no reusable row'
);
SELECT tests.assert_results_eq(
  $q$SELECT (
    NOT has_table_privilege('authenticated', 'public.staff_invite_insert_proofs', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.staff_invite_insert_proofs', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.staff_invite_insert_proofs', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.staff_invite_insert_proofs', 'DELETE')
  )::text$q$,
  ARRAY['true'],
  'authenticated clients have no access to private invite proof rows'
);
SELECT tests.assert_results_eq(
  $q$SELECT string_agg(a.attname, ',' ORDER BY key_column.ordinality)
      FROM pg_constraint constraint_row
      CROSS JOIN LATERAL unnest(constraint_row.conkey)
        WITH ORDINALITY AS key_column(attnum, ordinality)
      JOIN pg_attribute a
        ON a.attrelid = constraint_row.conrelid
       AND a.attnum = key_column.attnum
      WHERE constraint_row.conrelid = 'public.staff_invite_insert_proofs'::regclass
        AND constraint_row.contype = 'p'$q$,
  ARRAY['transaction_id'],
  'only one invite proof can exist per transaction'
);
SELECT tests.assert_results_eq(
  $q$SELECT count(*)::text
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE p.prosecdef
        AND p.oid <> 'public.accept_invite(text,text)'::regprocedure
        AND position('staff_invite_insert_proofs' IN pg_get_functiondef(p.oid)) > 0$q$,
  ARRAY['0'],
  'only canonical accept_invite may issue the private invite proof'
);
SELECT tests.assert_results_eq(
  $q$SELECT (
    position('app.avenize_staff_invite_verified' IN
      pg_get_functiondef('public.guard_staff_identity_scope()'::regprocedure)) = 0
    AND position('app.avenize_staff_invite_verified' IN
      pg_get_functiondef('public.accept_invite(text,text)'::regprocedure)) = 0
    AND position('set_config' IN
      pg_get_functiondef('public.accept_invite(text,text)'::regprocedure)) = 0
    AND position('auth.jwt()' IN
      pg_get_functiondef('public.guard_staff_identity_scope()'::regprocedure)) = 0
  )::text$q$,
  ARRAY['true'],
  'staff identity and invite redemption do not trust caller-settable GUCs'
);
RESET ROLE;
SELECT set_config('request.jwt.claims', '', false);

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
