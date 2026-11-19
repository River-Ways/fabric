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

-- Assert that a statement is rejected by a foreign-key constraint.
CREATE OR REPLACE FUNCTION tests.assert_fk_rejected(
  p_sql text, p_description text
) RETURNS void LANGUAGE plpgsql AS $assert_fk$
BEGIN
  BEGIN
    EXECUTE p_sql;
  EXCEPTION WHEN foreign_key_violation THEN
    RAISE NOTICE 'ok - %', p_description;
    RETURN;
  END;
  RAISE EXCEPTION 'FAIL - % (foreign-key violation was not raised)', p_description;
END;
$assert_fk$;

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
    ('22222222-2222-2222-2222-222222222222', 'owner-b@biz-b.test')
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
    ('aa000000-0000-0000-0000-000000000003', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', 'Staff A', 'staff-a@biz-a.test', 'staff', 'staff')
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

  INSERT INTO public.contacts (id, business_id, name, full_name, email)
  VALUES ('cccc000a-0000-0000-0000-000000000001',
          'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
          'Business A contact', 'Business A contact', 'a@biz-a.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.customer_success_accounts (id, business_id, contact_id, owner_id)
  VALUES
    ('ccaa0001-0000-0000-0000-000000000001',
     'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
     'cccc000a-0000-0000-0000-000000000001',
     'aa000000-0000-0000-0000-000000000001'),
    ('ccbb0001-0000-0000-0000-000000000001',
     'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
     'cccc0001-0000-0000-0000-000000000001',
     'bb000000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.customer_success_actions
    (id, business_id, success_account_id, action_type, title, owner_id)
  VALUES
    ('ccaa0002-0000-0000-0000-000000000001',
     'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
     'ccaa0001-0000-0000-0000-000000000001',
     'check_in', 'Business A check-in', 'aa000000-0000-0000-0000-000000000001'),
    ('ccbb0002-0000-0000-0000-000000000001',
     'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
     'ccbb0001-0000-0000-0000-000000000001',
     'check_in', 'Business B check-in', 'bb000000-0000-0000-0000-000000000001')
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
-- CUSTOMER SUCCESS RELATIONAL TENANT BOUNDARY
-- These inserts run as the table owner so RLS cannot mask a missing composite
-- foreign key. Each must fail because the referenced row belongs to another
-- business. The valid A/B fixtures above are positive controls.
-- ------------------------------------------------------------------
SELECT tests.assert_fk_rejected(
  'INSERT INTO public.customer_success_accounts (business_id, contact_id, owner_id)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''cccc0001-0000-0000-0000-000000000001'',
           ''aa000000-0000-0000-0000-000000000001'')',
  'Customer Success account cannot reference another business contact'
);

SELECT tests.assert_fk_rejected(
  'INSERT INTO public.customer_success_accounts (business_id, contact_id, owner_id)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''cccc000a-0000-0000-0000-000000000001'',
           ''bb000000-0000-0000-0000-000000000001'')',
  'Customer Success account cannot reference another business owner'
);

SELECT tests.assert_fk_rejected(
  'INSERT INTO public.customer_success_actions (business_id, success_account_id, action_type, title, owner_id)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''ccbb0001-0000-0000-0000-000000000001'',
           ''check_in'', ''Cross-business account attempt'',
           ''aa000000-0000-0000-0000-000000000001'')',
  'Customer Success action cannot reference another business account'
);

SELECT tests.assert_fk_rejected(
  'INSERT INTO public.customer_success_actions (business_id, success_account_id, action_type, title, owner_id)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''ccaa0001-0000-0000-0000-000000000001'',
           ''check_in'', ''Cross-business owner attempt'',
           ''bb000000-0000-0000-0000-000000000001'')',
  'Customer Success action cannot reference another business owner'
);

-- ------------------------------------------------------------------
-- LEGAL CONTRACT -> CONTACT RELATIONAL TENANT BOUNDARY
-- ------------------------------------------------------------------
INSERT INTO public.legal_contracts
  (id, business_id, title, contact_id)
VALUES
  ('22220001-0000-0000-0000-0000000000a1',
   'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
   'Business A linked contract',
   'cccc000a-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

SELECT tests.assert_fk_rejected(
  'INSERT INTO public.legal_contracts (business_id, title, contact_id)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''Cross-business contact contract'',
           ''cccc0001-0000-0000-0000-000000000001'')',
  'Legal contract cannot reference another business contact'
);

-- ------------------------------------------------------------------
-- INVOICE -> CONTACT RELATIONAL TENANT BOUNDARY
-- The same-business invoice is a positive control. The negative insert runs
-- as the database owner so RLS cannot conceal a missing composite FK.
-- ------------------------------------------------------------------
INSERT INTO public.invoices
  (id, business_id, invoice_number, client_name, total, status, issue_date, contact_id)
VALUES
  ('11110001-0000-0000-0000-0000000000a1',
   'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
   'INV-A-CONTACT-001', 'Business A contact', 100, 'draft', CURRENT_DATE,
   'cccc000a-0000-0000-0000-000000000001')
ON CONFLICT (id) DO NOTHING;

SELECT tests.assert_fk_rejected(
  'INSERT INTO public.invoices (business_id, invoice_number, client_name, total, status, issue_date, contact_id)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'',
           ''INV-A-CROSS-CONTACT-001'', ''Cross-business contact'', 100, ''draft'', CURRENT_DATE,
           ''cccc0001-0000-0000-0000-000000000001'')',
  'Invoice cannot reference another business contact'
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
SET LOCAL ROLE authenticated;

-- TEST GROUP 1: cross-tenant READ on core business tables.
-- Acting as Owner A, every row scoped to Business B must be invisible.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');

-- A valid invoice request must not attach a contact from Business B.
-- The wrapper must reject before creating an invoice or invoice items.
DO $invoice_contact_rpc$
DECLARE
  v_result jsonb;
  v_count integer;
BEGIN
  v_result := public.create_invoice_for_contact(
    'Cross-business contact attempt',
    '[{"description":"Boundary probe","quantity":1,"unit_price":10}]'::jsonb,
    0, false, 0, NULL, NULL, NULL,
    'INV-TENANT-BOUNDARY-PROBE', CURRENT_DATE + INTERVAL '30 days',
    false, NULL, NULL,
    'aa000000-0000-0000-0000-000000000001',
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
    'cccc0001-0000-0000-0000-000000000001'
  );
  IF COALESCE((v_result->>'ok')::boolean, false) IS NOT FALSE
     OR v_result->>'error' <> 'CONTACT_NOT_FOUND' THEN
    RAISE EXCEPTION 'TEST FAIL: cross-business invoice contact was not rejected: %', v_result;
  END IF;

  SELECT count(*) INTO v_count
  FROM public.invoices
  WHERE business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'
    AND invoice_number = 'INV-TENANT-BOUNDARY-PROBE';
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: rejected contact attempt created an invoice';
  END IF;
  RAISE NOTICE 'TEST GROUP 1 PASS: invoice RPC rejects cross-business contact before invoice creation';
END
$invoice_contact_rpc$;

-- A valid contact link must use the authenticated staff identity even if
-- the caller supplies another tenant's staff ID as the legacy RPC parameter.
DO $invoice_staff_attribution$
DECLARE
  v_result jsonb;
  v_staff_id uuid;
  v_contact_id uuid;
BEGIN
  v_result := public.create_invoice_for_contact(
    'Session attribution probe',
    '[{"description":"Attribution probe","quantity":1,"unit_price":10}]'::jsonb,
    0, false, 0, NULL, NULL, NULL,
    'INV-SESSION-ATTRIBUTION-PROBE', CURRENT_DATE + INTERVAL '30 days',
    false, NULL, NULL,
    'bb000000-0000-0000-0000-000000000001',
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
    'cccc000a-0000-0000-0000-000000000001'
  );
  IF COALESCE((v_result->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: valid contact-aware invoice was not created: %', v_result;
  END IF;

  SELECT staff_id, contact_id
    INTO v_staff_id, v_contact_id
  FROM public.invoices
  WHERE id = (v_result->>'invoice_id')::uuid
    AND business_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

  IF v_staff_id IS DISTINCT FROM 'aa000000-0000-0000-0000-000000000001'::uuid THEN
    RAISE EXCEPTION 'TEST FAIL: invoice attribution did not use authenticated Business A staff';
  END IF;
  IF v_contact_id IS DISTINCT FROM 'cccc000a-0000-0000-0000-000000000001'::uuid THEN
    RAISE EXCEPTION 'TEST FAIL: invoice did not retain the selected same-business contact';
  END IF;
  RAISE NOTICE 'TEST GROUP 1 PASS: invoice contact link and staff attribution use authenticated tenant identity';
END
$invoice_staff_attribution$;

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
  v_rpc         TEXT;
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


  -- Canonical Intelligence Hub SECURITY DEFINER RPCs must reject
  -- cross-business callers and preserve same-business access.
  BEGIN
    FOREACH v_rpc IN ARRAY ARRAY[
      'capacity_intelligence',
      'process_bottleneck_intelligence',
      'risk_anomaly_intelligence',
      'revenue_forecast',
      'early_warnings',
      'opportunity_intelligence',
      'strategic_alignment',
      'sales_performance_intelligence',
      'cashflow_forecast_intelligence',
      'salary_affordability',
      'compensation_review_recommendation'
    ] LOOP
      v_hard_denied := false;
      BEGIN
        IF v_rpc IN ('revenue_forecast', 'cashflow_forecast_intelligence') THEN
          EXECUTE format('SELECT public.%I($1, 3)', v_rpc)
            USING 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid;
        ELSIF v_rpc = 'compensation_review_recommendation' THEN
          EXECUTE format('SELECT public.%I($1, $2)', v_rpc)
            USING 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid, 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid;
        ELSE
          EXECUTE format('SELECT public.%I($1)', v_rpc)
            USING 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'::uuid;
        END IF;
      EXCEPTION WHEN OTHERS THEN v_hard_denied := true; END;
      IF NOT v_hard_denied THEN
        RAISE EXCEPTION 'TEST FAIL: cross-tenant % allowed', v_rpc;
      END IF;

      IF v_rpc IN ('revenue_forecast', 'cashflow_forecast_intelligence') THEN
        EXECUTE format('SELECT public.%I($1, 3)', v_rpc)
          USING 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid;
      ELSIF v_rpc = 'compensation_review_recommendation' THEN
        EXECUTE format('SELECT public.%I($1, $2)', v_rpc)
          USING 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid, 'aa000000-0000-0000-0000-000000000001'::uuid;
      ELSE
        EXECUTE format('SELECT public.%I($1)', v_rpc)
          USING 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'::uuid;
      END IF;
    END LOOP;
  END;

  IF has_function_privilege('anon', 'public.capacity_intelligence(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.process_bottleneck_intelligence(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.risk_anomaly_intelligence(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.revenue_forecast(uuid,integer)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.early_warnings(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.opportunity_intelligence(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.strategic_alignment(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.sales_performance_intelligence(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.cashflow_forecast_intelligence(uuid,integer)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.salary_affordability(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.compensation_review_recommendation(uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anon retains execute access to a tenant-scoped intelligence RPC';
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
