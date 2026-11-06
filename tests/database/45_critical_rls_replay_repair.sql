-- Regression: the 041 permissive RLS policies must not survive replay.
-- Run against a disposable database after the full migration chain:
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_critical_rls_replay_repair.sql
--
-- This test is intentionally catalog/privilege based: it catches the exact
-- failure where 074 aborts on an already-existing policy and leaves 041's
-- permissive user_xp policy in place.

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;
CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

SELECT tests.assert_true(
  (SELECT count(*) = 4 AND bool_and(c.relrowsecurity)
   FROM pg_class c
   JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public'
     AND c.relname IN ('businesses', 'staff', 'business_branding', 'user_xp')),
  'RLS remains enabled on all four tenant-sensitive tables');

SELECT tests.assert_true(
  NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('businesses', 'staff', 'business_branding', 'user_xp')
      AND policyname IN (
        'Allow all on businesses', 'Allow all on staff',
        'Allow all on branding', 'Allow all on user_xp'
      )
      AND permissive = 'PERMISSIVE'
      AND (qual = 'true' OR qual = '(true)' OR with_check = 'true' OR with_check = '(true)')
  ),
  'no known permissive USING(true)/WITH CHECK(true) policy survives');

SELECT tests.assert_true(
  NOT has_table_privilege('anon', 'public.businesses', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.businesses', 'INSERT')
  AND NOT has_table_privilege('anon', 'public.businesses', 'UPDATE')
  AND NOT has_table_privilege('anon', 'public.businesses', 'DELETE')
  AND NOT has_table_privilege('anon', 'public.staff', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.staff', 'INSERT')
  AND NOT has_table_privilege('anon', 'public.staff', 'UPDATE')
  AND NOT has_table_privilege('anon', 'public.staff', 'DELETE')
  AND NOT has_table_privilege('anon', 'public.business_branding', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.business_branding', 'INSERT')
  AND NOT has_table_privilege('anon', 'public.business_branding', 'UPDATE')
  AND NOT has_table_privilege('anon', 'public.business_branding', 'DELETE')
  AND NOT has_table_privilege('anon', 'public.user_xp', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.user_xp', 'INSERT')
  AND NOT has_table_privilege('anon', 'public.user_xp', 'UPDATE')
  AND NOT has_table_privilege('anon', 'public.user_xp', 'DELETE'),
  'anon has no SELECT privilege on tenant-sensitive tables');

SELECT tests.assert_true(
  EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='user_xp'
          AND policyname='user_xp_own_select' AND qual LIKE '%auth.uid()%')
  AND EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='user_xp'
          AND policyname='user_xp_own_insert' AND with_check LIKE '%auth.uid()%')
  AND EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='user_xp'
          AND policyname='user_xp_own_update' AND qual LIKE '%auth.uid()%'
          AND with_check LIKE '%auth.uid()%')
  AND EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='user_xp'
          AND policyname='user_xp_own_delete' AND qual LIKE '%auth.uid()%'),
  'user_xp has all four caller-owned policies');

SELECT tests.assert_true(
  EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='businesses'
          AND policyname='businesses_own_select')
  AND EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff'
          AND policyname='staff_member_read')
  AND EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff'
          AND policyname='staff_owner_admin_manage')
  AND EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff'
          AND policyname='staff_self_update')
  AND EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='business_branding'
          AND policyname='business_branding_member_read')
  AND EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='business_branding'
          AND policyname='business_branding_owner_manager_write'),
  'final business, staff and branding tenant-scoped policies are present after later hardening');

ROLLBACK;
