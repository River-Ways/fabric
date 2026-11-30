-- ============================================
-- Export authorization (P0-3)
-- ============================================
-- Proves the server boundary enforces export authority, not just membership.
--
-- Defect under test: `export-business-data` runs with the service-role key and
-- only checked membership, so any `staff` member received a full business dump.
-- The role rules lived only in src/lib/permissions.ts (client-side).
--
-- Negative control: reverting `list_exportable_business_tables` to its
-- unconditional body and restoring the membership-only `data_exports` INSERT
-- policy makes GROUP 2 and GROUP 3 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/30_export_authorization.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$$;

CREATE OR REPLACE FUNCTION tests.assert_results_eq(
  p_query text, p_expected text[], p_description text
) RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_actual text[];
BEGIN
  EXECUTE format('SELECT array_agg((x)::text) FROM (%s) AS q(x)', p_query)
    INTO v_actual;
  IF COALESCE(v_actual, ARRAY[]::text[]) IS DISTINCT FROM COALESCE(p_expected, ARRAY[]::text[]) THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected %, got %', p_description, p_expected, v_actual;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_n int;
BEGIN
  BEGIN
    EXECUTE p_stmt;
    GET DIAGNOSTICS v_n = ROW_COUNT;
  EXCEPTION
    WHEN insufficient_privilege OR check_violation THEN
      RAISE NOTICE 'ok (denied with error): %', p_description;
      RETURN;
  END;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % -- statement changed % row(s)', p_description, v_n;
  END IF;
  RAISE NOTICE 'ok (denied): %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_allowed(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_n int;
BEGIN
  EXECUTE p_stmt;
  GET DIAGNOSTICS v_n = ROW_COUNT;
  IF v_n = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % -- statement changed 0 rows', p_description;
  END IF;
  RAISE NOTICE 'ok (allowed): %', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('11111111-1111-1111-1111-111111111111', 'owner-a@biz-a.test'),
    ('33333333-3333-3333-3333-333333333333', 'staff-a@biz-a.test'),
    ('44444444-4444-4444-4444-444444444444', 'manager-a@biz-a.test'),
    ('55555555-5555-5555-5555-555555555555', 'lead-a@biz-a.test'),
    ('22222222-2222-2222-2222-222222222222', 'owner-b@biz-b.test'),
    ('66666666-6666-6666-6666-666666666666', 'inactive-a@biz-a.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('aaa00000-0000-0000-0000-000000000001', 'Org A Exp'),
    ('bbb00000-0000-0000-0000-000000000001', 'Org B Exp')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Business A Exp', 'aaa00000-0000-0000-0000-000000000001'),
    ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Business B Exp', 'bbb00000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
    ('aa000000-0000-0000-0000-000000000001', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'Owner A',   'owner-a@biz-a.test',    'owner',    'owner', true, true),
    ('aa000000-0000-0000-0000-000000000003', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '33333333-3333-3333-3333-333333333333', 'Staff A',   'staff-a@biz-a.test',    'staff',    'staff', true, true),
    ('aa000000-0000-0000-0000-000000000004', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '44444444-4444-4444-4444-444444444444', 'Manager A', 'manager-a@biz-a.test',  'manager',  'staff', true, true),
    ('aa000000-0000-0000-0000-000000000005', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '55555555-5555-5555-5555-555555555555', 'Lead A',    'lead-a@biz-a.test',     'team_lead','staff', true, true),
    ('aa000000-0000-0000-0000-000000000006', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '66666666-6666-6666-6666-666666666666', 'Inactive A','inactive-a@biz-a.test', 'owner',    'owner', false, false),
    ('bb000000-0000-0000-0000-000000000001', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', '22222222-2222-2222-2222-222222222222', 'Owner B',   'owner-b@biz-b.test',    'owner',    'owner', true, true)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

SET LOCAL ROLE authenticated;

-- TEST GROUP 1: only owner/admin are authorized for a business-wide export.
SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SELECT tests.assert_results_eq(
  'SELECT public.can_export_business_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')::text',
  ARRAY['true'], 'owner is authorized for a business-wide export');

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  'SELECT public.can_export_business_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')::text',
  ARRAY['false'], 'plain staff is NOT authorized for a business-wide export');

SELECT tests.set_user('55555555-5555-5555-5555-555555555555');
SELECT tests.assert_results_eq(
  'SELECT public.can_export_business_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')::text',
  ARRAY['false'], 'team_lead is NOT authorized for a business-wide export');

-- TEST GROUP 2: table discovery is not a disclosure bypass.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.list_exportable_business_tables()',
  ARRAY['0'], 'plain staff cannot enumerate the exportable table surface');

SELECT tests.set_user('55555555-5555-5555-5555-555555555555');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.list_exportable_business_tables()',
  ARRAY['0'], 'team_lead cannot enumerate the exportable table surface');

SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SELECT tests.assert_results_eq(
  'SELECT (count(*) > 0)::text FROM public.list_exportable_business_tables()',
  ARRAY['true'], 'owner can enumerate the exportable table surface');

-- TEST GROUP 3: data_exports INSERT requires export authority.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_denied(
  'INSERT INTO public.data_exports (business_id, user_id, export_type, entity_type)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''33333333-3333-3333-3333-333333333333'', ''json'', ''all'')',
  'plain staff cannot create an export record');

SELECT tests.set_user('55555555-5555-5555-5555-555555555555');
SELECT tests.assert_denied(
  'INSERT INTO public.data_exports (business_id, user_id, export_type, entity_type)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''55555555-5555-5555-5555-555555555555'', ''json'', ''all'')',
  'team_lead cannot create an export record');

-- Forging another user's id must not help.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_denied(
  'INSERT INTO public.data_exports (business_id, user_id, export_type, entity_type)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''11111111-1111-1111-1111-111111111111'', ''json'', ''all'')',
  'staff cannot create an export record attributed to the owner');

-- Cross-business: a staff member cannot create an export in another business.
SELECT tests.assert_denied(
  'INSERT INTO public.data_exports (business_id, user_id, export_type, entity_type)
   VALUES (''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'', ''33333333-3333-3333-3333-333333333333'', ''json'', ''all'')',
  'staff cannot create an export record for another business');

-- Manager holds scoped (not business-wide) authority.
SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_results_eq(
  'SELECT public.can_export_scoped_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')::text',
  ARRAY['true'], 'manager is authorized for a scoped export');
SELECT tests.assert_results_eq(
  'SELECT public.can_export_business_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')::text',
  ARRAY['false'], 'manager is NOT authorized for a business-wide export');
SELECT tests.assert_allowed(
  'INSERT INTO public.data_exports (business_id, user_id, export_type, entity_type)
   VALUES (''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''44444444-4444-4444-4444-444444444444'', ''json'', ''invoices'')',
  'manager can create a scoped export record');

-- TEST GROUP 3b: entity-aware export authorization mirrors canExport(role, module).
-- This is the row-data boundary; the one-argument wrapper above is only a
-- broad record-management check and must never authorize scoped row reads.

SELECT tests.set_user('11111111-1111-1111-1111-111111111111');
SELECT tests.assert_results_eq(
  'SELECT bool_and(public.can_export_scoped_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', entity)::text = ''true'')::text FROM unnest(ARRAY[''invoices'',''quotes'',''payments'',''tasks'',''projects'',''staff'',''contacts'',''inventory'',''documents'']) entity',
  ARRAY['true'], 'owner can export every supported scoped entity');

SELECT tests.set_user('44444444-4444-4444-4444-444444444444');
SELECT tests.assert_results_eq(
  'SELECT bool_and(public.can_export_scoped_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', entity)::text = ''true'')::text FROM unnest(ARRAY[''invoices'',''quotes'',''payments'',''tasks'',''projects'',''staff'']) entity',
  ARRAY['true'], 'manager can export invoices, tasks, projects and staff');
SELECT tests.assert_results_eq(
  'SELECT bool_and(NOT public.can_export_scoped_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', entity))::text FROM unnest(ARRAY[''contacts'',''inventory'',''documents'']) entity',
  ARRAY['true'], 'manager cannot export clients, inventory or documents without export/manage permission');

SELECT tests.set_user('22222222-2222-2222-2222-222222222222');
SELECT tests.assert_results_eq(
  'SELECT bool_and(public.can_export_scoped_data(''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'', entity))::text FROM unnest(ARRAY[''invoices'',''quotes'',''payments'',''tasks'',''projects'',''staff'',''contacts'',''inventory'',''documents'']) entity',
  ARRAY['true'], 'owner B can export scoped entities in Business B');
SELECT tests.assert_results_eq(
  'SELECT bool_and(NOT public.can_export_scoped_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', entity))::text FROM unnest(ARRAY[''invoices'',''tasks'',''staff'',''contacts'']) entity',
  ARRAY['true'], 'owner B cannot export scoped entities in Business A');

SELECT tests.set_user('55555555-5555-5555-5555-555555555555');
SELECT tests.assert_results_eq(
  'SELECT public.can_export_scoped_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''tasks'')::text',
  ARRAY['true'], 'team lead can export tasks because tasks permission includes manage');
SELECT tests.assert_results_eq(
  'SELECT bool_and(NOT public.can_export_scoped_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', entity))::text FROM unnest(ARRAY[''invoices'',''projects'',''staff'',''contacts'',''inventory'',''documents'']) entity',
  ARRAY['true'], 'team lead cannot export entities without export/manage permission');

SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_results_eq(
  'SELECT bool_and(NOT public.can_export_scoped_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', entity))::text FROM unnest(ARRAY[''invoices'',''tasks'',''projects'',''staff'',''contacts'',''inventory'',''documents'']) entity',
  ARRAY['true'], 'plain staff cannot export any supported scoped entity');
SELECT tests.assert_results_eq(
  'SELECT public.can_export_scoped_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'', ''unknown_entity'')::text',
  ARRAY['false'], 'unknown entity types fail closed');

-- TEST GROUP 4: an inactive owner has no export authority (fail closed).
SELECT tests.set_user('66666666-6666-6666-6666-666666666666');
SELECT tests.assert_results_eq(
  'SELECT public.can_export_business_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')::text',
  ARRAY['false'], 'an inactive owner has no export authority');
SELECT tests.assert_results_eq(
  'SELECT count(*) FROM public.list_exportable_business_tables()',
  ARRAY['0'], 'an inactive owner cannot enumerate the exportable table surface');

-- TEST GROUP 5: cross-business owner isolation.
SELECT tests.set_user('22222222-2222-2222-2222-222222222222');
SELECT tests.assert_results_eq(
  'SELECT public.can_export_business_data(''aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'')::text',
  ARRAY['false'], 'Owner B has no export authority over Business A');
SELECT tests.assert_results_eq(
  'SELECT public.can_export_business_data(''bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb'')::text',
  ARRAY['true'], 'Owner B retains authority over Business B');

-- TEST GROUP 6: the authority resolver is not reachable by authenticated users.
SELECT tests.set_user('33333333-3333-3333-3333-333333333333');
SELECT tests.assert_denied(
  'SELECT * FROM public.export_authority_for_user(''11111111-1111-1111-1111-111111111111'')',
  'authenticated cannot call the raw authority resolver for another user');

RESET ROLE;

-- TEST GROUP 7: Storage artifacts require current authority at read time.
-- This is a structural database regression assertion; the live signed-URL
-- revocation path still requires an isolated Supabase/Postgres integration test.
DO $storage_export_policy_test$
DECLARE
  v_qual text;
  v_bypass_count integer;
BEGIN
  SELECT qual INTO v_qual
    FROM pg_policies
   WHERE schemaname = 'storage'
     AND tablename = 'objects'
     AND policyname = 'data_exports_storage_read_current_authority'
     AND cmd = 'SELECT';

  IF v_qual IS NULL
     OR v_qual NOT LIKE '%data-exports%'
     OR v_qual NOT LIKE '%data_exports%'
     OR v_qual NOT LIKE '%auth.uid()%'
     OR v_qual NOT LIKE '%completed%'
     OR v_qual NOT LIKE '%can_export_business_data%'
     OR v_qual NOT LIKE '%can_export_scoped_data%' THEN
    RAISE EXCEPTION 'TEST FAIL: Storage export policy must bind bucket, user, completion and current export authority';
  END IF;

  SELECT count(*) INTO v_bypass_count
    FROM pg_policies
   WHERE schemaname = 'storage'
     AND tablename = 'objects'
     AND cmd IN ('SELECT', 'ALL')
     AND policyname <> 'data_exports_storage_read_current_authority'
     AND (
       COALESCE(qual, '') ILIKE '%data-exports%'
       OR COALESCE(qual, '') !~* '\mbucket_id\M'
     );

  IF v_bypass_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: found % potentially broad Storage read policies that could bypass export authority', v_bypass_count;
  END IF;
  RAISE NOTICE 'ok: Storage export reads require current authority and no broad bypass policy exists';
END
$storage_export_policy_test$;

-- TEST GROUP 8: effective function ACLs preserve the private resolver boundary.
-- These checks catch direct role grants that a REVOKE FROM PUBLIC alone misses.
DO $export_function_acl_test$
BEGIN
  IF has_function_privilege('anon', 'public.can_export_business_data(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.can_export_scoped_data(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.can_export_scoped_data(uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.export_authority_for_user(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.list_exportable_business_tables()', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anon can execute an export authorization or table-discovery function';
  END IF;

  IF has_function_privilege('authenticated', 'public.export_authority_for_user(uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.data_exports_default_owner()', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated can directly execute a private export helper';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.can_export_business_data(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.can_export_scoped_data(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.can_export_scoped_data(uuid,text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.list_exportable_business_tables()', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated lacks a required scoped export function grant';
  END IF;
  RAISE NOTICE 'ok: export function ACLs deny anon/private-helper access and preserve required authenticated wrappers';
END
$export_function_acl_test$;

SELECT set_config('request.jwt.claims', '', false);

ROLLBACK;
