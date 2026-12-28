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
    ('44444444-4444-4444-4444-444444444444', 'inactive-owner-a@biz-a.test')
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

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, active, is_active)
  VALUES
    ('aa000000-0000-0000-0000-000000000001', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'Owner A', 'owner-a@biz-a.test', 'owner', 'owner', TRUE, TRUE),
    ('bb000000-0000-0000-0000-000000000001', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '22222222-2222-2222-2222-222222222222', 'Owner B', 'owner-b@biz-b.test', 'owner', 'owner', TRUE, TRUE),
    ('aa000000-0000-0000-0000-000000000003', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', 'Staff A', 'staff-a@biz-a.test', 'staff', 'staff', TRUE, TRUE),
    ('aa000000-0000-0000-0000-000000000004', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444', 'Inactive Owner A', 'inactive-owner-a@biz-a.test', 'owner', 'owner', FALSE, FALSE)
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
-- TEST GROUP 6: Project task review lifecycle and reviewer authorization.
-- Uses the two-business fixtures seeded above. These assertions exercise the
-- actual SECURITY DEFINER RPC and triggers under authenticated role context.
-- ------------------------------------------------------------------
RESET ROLE;
INSERT INTO public.projects (id, business_id, name, status, owner_id)
VALUES
  ('aabb0000-0000-0000-0000-000000000001',
   'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
   'Business A review fixture', 'active',
   'aa000000-0000-0000-0000-000000000001'),
  ('bbcc0000-0000-0000-0000-000000000001',
   'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
   'Business B review fixture', 'active',
   'bb000000-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.tasks
  (id, business_id, project_id, title, status, priority, created_by,
   review_status, review_comment, reviewed_by, reviewed_at)
VALUES
  ('aabb0000-0000-0000-0000-000000000011',
   'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
   'aabb0000-0000-0000-0000-000000000001',
   'Business A task awaiting review', 'done', 'medium',
   'aa000000-0000-0000-0000-000000000001',
   'pending', NULL, NULL, NULL),
  ('bbcc0000-0000-0000-0000-000000000011',
   'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
   'bbcc0000-0000-0000-0000-000000000001',
   'Business B private task', 'done', 'medium',
   'bb000000-0000-0000-0000-000000000001',
   'pending', NULL, NULL, NULL),
  ('aabb0000-0000-0000-0000-000000000012',
   'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
   'aabb0000-0000-0000-0000-000000000001',
   'Dependent task blocked by review', 'todo', 'medium',
   'aa000000-0000-0000-0000-000000000001',
   'pending', NULL, NULL, NULL)
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.work_dependencies
  (business_id, dependent_type, dependent_id, prerequisite_type, prerequisite_id, satisfied)
VALUES
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'task',
   'aabb0000-0000-0000-0000-000000000012', 'task',
   'aabb0000-0000-0000-0000-000000000011', TRUE)
ON CONFLICT (dependent_type, dependent_id, prerequisite_type, prerequisite_id)
DO UPDATE SET satisfied = EXCLUDED.satisfied;

SET LOCAL ROLE authenticated;

-- An owner cannot use the SECURITY DEFINER RPC to review another business'
-- project task, even when the UUID is known.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
DO $cross_business_review$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM * FROM public.review_project_task(
      'bbcc0000-0000-0000-0000-000000000011',
      'satisfactory',
      NULL
    );
  EXCEPTION WHEN insufficient_privilege OR no_data_found THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL - Business A owner reviewed a Business B task';
  END IF;
  RAISE NOTICE 'ok - cross-business task review is denied';
END
$cross_business_review$;

-- A deactivated former owner must not retain review authority.
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
DO $inactive_reviewer$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM * FROM public.review_project_task(
      'aabb0000-0000-0000-0000-000000000011',
      'satisfactory',
      NULL
    );
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL - deactivated owner retained task review authority';
  END IF;
  RAISE NOTICE 'ok - deactivated former owner cannot review tasks';
END
$inactive_reviewer$;

-- A non-reviewer in Business A cannot write review metadata directly.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
DO $non_reviewer_direct_write$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    UPDATE public.tasks
       SET review_status = 'satisfactory',
           reviewed_by = 'aa000000-0000-0000-0000-000000000003',
           reviewed_at = now()
     WHERE id = 'aabb0000-0000-0000-0000-000000000011';
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL - ordinary staff changed protected review metadata';
  END IF;
  RAISE NOTICE 'ok - ordinary staff cannot write review metadata directly';
END
$non_reviewer_direct_write$;

-- Owner approval records the reviewer and timestamp. Rework requires feedback,
-- changes task status, and preserves the explicit needs_rework decision.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
DO $review_lifecycle$
DECLARE
  v_row record;
  v_denied boolean := false;
BEGIN
  SELECT * INTO v_row
    FROM public.review_project_task(
      'aabb0000-0000-0000-0000-000000000011',
      'satisfactory',
      'Reviewed and accepted'
    );
  IF v_row.review_status <> 'satisfactory'
     OR v_row.reviewed_by <> 'aa000000-0000-0000-0000-000000000001'
     OR v_row.reviewed_at IS NULL
     OR v_row.status <> 'done' THEN
    RAISE EXCEPTION 'FAIL - approval did not persist reviewer attribution and accepted status';
  END IF;

  -- Reopening via ordinary status update must clear the prior approval.
  UPDATE public.tasks
     SET status = 'in_progress'
   WHERE id = 'aabb0000-0000-0000-0000-000000000011';
  IF NOT EXISTS (
    SELECT 1 FROM public.tasks
     WHERE id = 'aabb0000-0000-0000-0000-000000000011'
       AND status = 'in_progress'
       AND review_status = 'pending'
       AND review_comment IS NULL
       AND reviewed_by IS NULL
       AND reviewed_at IS NULL
  ) THEN
    RAISE EXCEPTION 'FAIL - reopening did not clear stale approval metadata';
  END IF;

  -- Complete again and reject with mandatory feedback.
  UPDATE public.tasks
     SET status = 'done'
   WHERE id = 'aabb0000-0000-0000-0000-000000000011';

  BEGIN
    PERFORM * FROM public.review_project_task(
      'aabb0000-0000-0000-0000-000000000011',
      'needs_rework',
      'Please correct the acceptance criteria'
    );
  EXCEPTION WHEN OTHERS THEN
    RAISE EXCEPTION 'FAIL - valid rework review failed: %', SQLERRM;
  END;

  IF NOT EXISTS (
    SELECT 1 FROM public.tasks
     WHERE id = 'aabb0000-0000-0000-0000-000000000011'
       AND status = 'in_progress'
       AND review_status = 'needs_rework'
       AND review_comment = 'Please correct the acceptance criteria'
       AND reviewed_by = 'aa000000-0000-0000-0000-000000000001'
       AND reviewed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'FAIL - rework decision was erased or reviewer attribution missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.work_dependencies
     WHERE business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
       AND dependent_id = 'aabb0000-0000-0000-0000-000000000012'
       AND prerequisite_id = 'aabb0000-0000-0000-0000-000000000011'
       AND satisfied = FALSE
  ) THEN
    RAISE EXCEPTION 'FAIL - dependent task blocker was not reopened by rework decision';
  END IF;

  -- A second review with the same decision must not be mistaken for an
  -- ordinary reopen. The review RPC refreshes reviewer metadata/timestamp.
  UPDATE public.tasks
     SET status = 'done'
   WHERE id = 'aabb0000-0000-0000-0000-000000000011';
  SELECT * INTO v_row
    FROM public.review_project_task(
      'aabb0000-0000-0000-0000-000000000011',
      'needs_rework',
      'Second review: another correction is required'
    );
  IF v_row.review_status <> 'needs_rework'
     OR v_row.status <> 'in_progress'
     OR v_row.review_comment <> 'Second review: another correction is required'
     OR v_row.reviewed_by <> 'aa000000-0000-0000-0000-000000000001' THEN
    RAISE EXCEPTION 'FAIL - repeated rework decision was erased by reopen trigger';
  END IF;

  -- A subsequent completion can be approved, proving that rework does not
  -- strand the task in a non-reviewable state.
  UPDATE public.tasks
     SET status = 'done'
   WHERE id = 'aabb0000-0000-0000-0000-000000000011';
  SELECT * INTO v_row
    FROM public.review_project_task(
      'aabb0000-0000-0000-0000-000000000011',
      'satisfactory',
      'Corrections verified and accepted'
    );
  IF v_row.review_status <> 'satisfactory'
     OR v_row.status <> 'done'
     OR v_row.review_comment <> 'Corrections verified and accepted'
     OR v_row.reviewed_by <> 'aa000000-0000-0000-0000-000000000001' THEN
    RAISE EXCEPTION 'FAIL - task could not be approved after rework';
  END IF;

  RAISE NOTICE 'ok - approval, reopen reset, first and repeated rework, and re-approval lifecycle work';
END
$review_lifecycle$;

-- Rework cannot be submitted without an actionable comment.
UPDATE public.tasks
   SET status = 'done'
 WHERE id = 'aabb0000-0000-0000-0000-000000000011';
DO $rework_feedback_required$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    PERFORM * FROM public.review_project_task(
      'aabb0000-0000-0000-0000-000000000011',
      'needs_rework',
      '   '
    );
  EXCEPTION WHEN invalid_parameter_value THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL - rework decision accepted empty feedback';
  END IF;
  RAISE NOTICE 'ok - rework feedback is mandatory';
END
$rework_feedback_required$;

RESET ROLE;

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
