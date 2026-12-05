-- ===========================================================================
-- Unprotected-table RLS closure
-- ===========================================================================
-- Regression test for tables that `078_enable_rls_unprotected_tables.sql`
-- targeted but could never reach: 078 sorts at position 77 while the tables are
-- created at position 109 by `20260101000004_gap_fill_modules.sql`. Every block
-- in 078 is guarded by `EXCEPTION WHEN undefined_table THEN RAISE NOTICE
-- 'skipping'`, so the guard turned a real failure into a silent skip and the
-- tables were later created with RLS disabled while still granting full DML to
-- `authenticated`.
--
-- Confirmed defect (authenticated caller with no membership in the target
-- business): read, update and delete of a foreign business's
-- `purchase_request_items` all succeeded. `rfq_line_items` carried the same
-- hole; `webhook_logs` and four platform-global config tables were likewise
-- exposed.
--
-- Groups:
--   1. RLS is enabled on every affected table.
--   2. Cross-tenant read/update/delete is denied on the business-scoped tables.
--   3. Platform-global config tables deny `authenticated` outright.
--   4. Positive control: the owning business's member still reads its own rows.
--
-- Negative control: `ALTER TABLE public.purchase_request_items DISABLE ROW LEVEL
-- SECURITY` makes GROUP 2 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/33_unprotected_table_rls.sql
-- ===========================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_call_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- call was NOT denied', p_description;
END $$;

-- A client role must not be able to read a deny-all table. Either shape is
-- correct: the role lacks the table privilege outright (a hard
-- `insufficient_privilege`), or RLS filters every row (an empty result). What
-- must never happen is a row coming back.
CREATE OR REPLACE FUNCTION tests.assert_no_client_read(p_table text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_n int;
BEGIN
  BEGIN
    EXECUTE format('SELECT count(*) FROM public.%I', p_table) INTO v_n;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % -- read returned % row(s)', p_description, v_n;
  END IF;
  RAISE NOTICE 'ok (empty): %', p_description;
END $$;

-- A client role must not be able to mutate a deny-all table. As above, either a
-- hard permission error or zero affected rows is acceptable; a changed row is not.
CREATE OR REPLACE FUNCTION tests.assert_no_client_write(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_n int;
BEGIN
  BEGIN
    EXECUTE p_stmt;
    GET DIAGNOSTICS v_n = ROW_COUNT;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % -- write touched % row(s)', p_description, v_n;
  END IF;
  RAISE NOTICE 'ok (empty): %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- ---------------------------------------------------------------------------
-- Fixtures: two businesses in different organizations, each with an owner.
-- ---------------------------------------------------------------------------
DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('c1000000-0000-0000-0000-000000000001', 'owner-a@rls.test'),
    ('d1000000-0000-0000-0000-000000000002', 'owner-b@rls.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('ccc10000-0000-0000-0000-000000000001', 'Org A Rls'),
    ('ddd10000-0000-0000-0000-000000000001', 'Org B Rls')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('c1111111-1111-1111-1111-111111111111', 'Business A Rls', 'ccc10000-0000-0000-0000-000000000001'),
    ('d1111111-1111-1111-1111-111111111111', 'Business B Rls', 'ddd10000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('c1000000-0000-0000-0000-000000000001', 'c1111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-000000000001', 'Owner A Rls', 'owner-a@rls.test', 'owner', 'owner', true, true),
    ('d1000000-0000-0000-0000-000000000002', 'd1111111-1111-1111-1111-111111111111', 'd1000000-0000-0000-0000-000000000002', 'Owner B Rls', 'owner-b@rls.test', 'owner', 'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- Business A's procurement records.
DO $seed$
DECLARE
  v_request uuid;
  v_rfq uuid;
BEGIN
  INSERT INTO public.purchase_requests (business_id, title)
    VALUES ('c1111111-1111-1111-1111-111111111111', 'RLS-CLOSURE-PR')
    RETURNING id INTO v_request;

  INSERT INTO public.purchase_request_items (request_id, description, quantity, unit)
    VALUES (v_request, 'RLS-CLOSURE-ITEM', 42, 'each');

  INSERT INTO public.rfqs (business_id, vendor_name, notes)
    VALUES ('c1111111-1111-1111-1111-111111111111', 'Vendor Rls', 'RLS-CLOSURE-RFQ')
    RETURNING id INTO v_rfq;

  INSERT INTO public.rfq_line_items (rfq_id, description, quantity, unit_price, total)
    VALUES (v_rfq, 'RLS-CLOSURE-RFQ-ITEM', 3, 10, 30);
END $seed$;

-- ---------------------------------------------------------------------------
-- GROUP 1: RLS is enabled on every affected table.
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  (SELECT bool_and(c.relrowsecurity) FROM pg_class c
     JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public' AND c.relname IN (
     'purchase_request_items', 'rfq_line_items', 'webhook_logs',
     'health_metric_map', 'intelligence_notification_log',
     'avenize_country_rules', 'avenize_country_localizations')),
  'RLS is enabled on all seven previously-unprotected tables');

-- Anonymous callers must not retain direct grants on private tenant/identity data.
SELECT tests.assert_true(
  NOT has_table_privilege('anon', 'public.businesses', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.businesses', 'INSERT')
  AND NOT has_table_privilege('anon', 'public.businesses', 'UPDATE')
  AND NOT has_table_privilege('anon', 'public.businesses', 'DELETE')
  AND NOT has_table_privilege('anon', 'public.businesses', 'TRUNCATE')
  AND NOT has_table_privilege('anon', 'public.user_xp', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.user_xp', 'INSERT')
  AND NOT has_table_privilege('anon', 'public.user_xp', 'UPDATE')
  AND NOT has_table_privilege('anon', 'public.user_xp', 'DELETE')
  AND NOT has_table_privilege('anon', 'public.user_xp', 'TRUNCATE'),
  'anon has no direct access or write grants on businesses or user_xp');

-- ---------------------------------------------------------------------------
-- GROUP 2: cross-tenant read/update/delete is denied on business-scoped tables.
-- Owner B is a member of business B only.
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT tests.set_user('d1000000-0000-0000-0000-000000000002');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.purchase_request_items
     WHERE description = 'RLS-CLOSURE-ITEM') = 0,
  'owner B cannot read business A purchase_request_items');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.purchase_request_items
     WHERE request_id IN (SELECT id FROM public.purchase_requests
                          WHERE title = 'RLS-CLOSURE-PR')
       AND quantity = 42) = 0,
  'business A purchase_request_items are invisible to owner B by parent id too');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.rfq_line_items
     WHERE description = 'RLS-CLOSURE-RFQ-ITEM') = 0,
  'owner B cannot read business A rfq_line_items');

-- An UPDATE against another tenant's rows must affect nothing.
DO $$
DECLARE v_n int;
BEGIN
  UPDATE public.purchase_request_items SET quantity = 9999
    WHERE description = 'RLS-CLOSURE-ITEM';
  GET DIAGNOSTICS v_n = ROW_COUNT;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant UPDATE of purchase_request_items touched % rows', v_n;
  END IF;
  RAISE NOTICE 'ok: cross-tenant UPDATE of purchase_request_items affected 0 rows';
END $$;

DO $$
DECLARE v_n int;
BEGIN
  DELETE FROM public.rfq_line_items WHERE description = 'RLS-CLOSURE-RFQ-ITEM';
  GET DIAGNOSTICS v_n = ROW_COUNT;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant DELETE of rfq_line_items touched % rows', v_n;
  END IF;
  RAISE NOTICE 'ok: cross-tenant DELETE of rfq_line_items affected 0 rows';
END $$;

-- ---------------------------------------------------------------------------
-- GROUP 3: platform-global config tables deny `authenticated`. Either the role
-- lacks the privilege outright, or RLS yields an empty result set; a returned
-- row is the failure in both shapes.
-- ---------------------------------------------------------------------------
SELECT tests.assert_no_client_read('health_metric_map',
  'authenticated reads no rows from health_metric_map');

SELECT tests.assert_no_client_read('intelligence_notification_log',
  'authenticated reads no rows from intelligence_notification_log');

SELECT tests.assert_no_client_read('avenize_country_rules',
  'authenticated reads no rows from avenize_country_rules');

SELECT tests.assert_no_client_read('avenize_country_localizations',
  'authenticated reads no rows from avenize_country_localizations');

SELECT tests.assert_no_client_write(
  $stmt$ UPDATE public.avenize_country_rules SET rule_value = '{"tampered": true}'::jsonb WHERE is_active $stmt$,
  'authenticated cannot rewrite avenize_country_rules for every tenant');

-- ---------------------------------------------------------------------------
-- GROUP 4: positive control. Business A's owner still sees business A's rows,
-- so the closure tightens the boundary without breaking the feature.
-- ---------------------------------------------------------------------------
SELECT tests.set_user('c1000000-0000-0000-0000-000000000001');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.purchase_request_items
     WHERE description = 'RLS-CLOSURE-ITEM') = 1,
  'owner A still reads their own purchase_request_items');

SELECT tests.assert_true(
  (SELECT count(*) FROM public.rfq_line_items
     WHERE description = 'RLS-CLOSURE-RFQ-ITEM') = 1,
  'owner A still reads their own rfq_line_items');

RESET ROLE;

ROLLBACK;
