-- =============================================================================
-- REGRESSION - resource-ownership (BOLA/IDOR) guards on SECURITY DEFINER RPCs
-- =============================================================================
-- Guards the defect fixed by
--   supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzz_redteam_resource_ownership_closure.sql
--
-- SECURITY DEFINER bypasses RLS, so authorization must live INSIDE the
-- function. These RPCs took a bare resource id and never proved the caller
-- belonged to the business that owns the row. Reproduced with two synthetic
-- tenants before the fix:
--   * tenant-A owner READ tenant-B account balance (5,000,000)
--   * tenant-A owner READ tenant-B org chart (names + emails) and OKR progress
--   * tenant-A owner MUTATED tenant-B recommendation lifecycle + leave balance
--   * an ANONYMOUS caller (no JWT) READ tenant-B account balance + OKR progress
--     because is_business_member() treated "no JWT subject" as a server session
--     and every one of these functions was EXECUTE-able by PUBLIC/anon.
--
-- This suite asserts the EFFECTIVE post-chain state (the 998 blanket grant and
-- the zz_ closure sort around every dated migration, so an isolated unit check
-- cannot see it) and proves the guards did not over-restrict: same-tenant
-- access still works and service_role keeps the internal calls.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/46_resource_ownership_authorization.sql
-- =============================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.ro_set_user(p_user_uuid uuid)
RETURNS void LANGUAGE sql AS $t$
  SELECT set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
$t$;

CREATE OR REPLACE FUNCTION tests.ro_assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $t$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $t$;

CREATE OR REPLACE FUNCTION tests.ro_assert_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $t$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- call was NOT denied', p_description;
END $t$;

CREATE OR REPLACE FUNCTION tests.ro_assert_ok(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $t$
BEGIN
  EXECUTE p_stmt;
  RAISE NOTICE 'ok (allowed): %', p_description;
END $t$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- ---------------------------------------------------------------------------
-- Fixture: tenant A (attacker) and tenant B (victim), each with an owner.
-- ---------------------------------------------------------------------------
DO $fixture$
DECLARE
  a_org uuid := 'aaa10000-0000-0000-0000-00000000a001';
  b_org uuid := 'bbb10000-0000-0000-0000-00000000b001';
  a_biz uuid := 'aaa10000-0000-0000-0000-00000000a002';
  b_biz uuid := 'bbb10000-0000-0000-0000-00000000b002';
  b_owner uuid := 'bbb10000-0000-0000-0000-00000000b003';
  b_acct uuid := 'bbb10000-0000-0000-0000-00000000b004';
  b_je uuid := 'bbb10000-0000-0000-0000-00000000b005';
  b_obj uuid := 'bbb10000-0000-0000-0000-00000000b006';
  b_lt uuid := 'bbb10000-0000-0000-0000-00000000b007';
  b_claim uuid := 'bbb10000-0000-0000-0000-00000000b008';
  b_search uuid := 'bbb10000-0000-0000-0000-00000000b009';
  b_timesheet uuid := 'bbb10000-0000-0000-0000-00000000b00a';
  b_timeoff uuid := 'bbb10000-0000-0000-0000-00000000b00b';
  b_notif uuid := 'bbb10000-0000-0000-0000-00000000b00c';
  ro_ach uuid := 'bbb10000-0000-0000-0000-00000000c001';
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('aaa10000-0000-0000-0000-000000000001', 'owner-a@ro.test'),
    ('bbb10000-0000-0000-0000-000000000001', 'owner-b@ro.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name, created_at, updated_at) VALUES
    (a_org, 'Org A RO', now(), now()),
    (b_org, 'Org B RO', now(), now())
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, base_currency, organization_id, entity_type) VALUES
    (a_biz, 'Tenant A RO', 'NGN', a_org, 'company'),
    (b_biz, 'Tenant B RO', 'NGN', b_org, 'company')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role) VALUES
    ('aaa10000-0000-0000-0000-0000000000a1', a_biz, 'aaa10000-0000-0000-0000-000000000001', 'Owner A', 'owner-a@ro.test', 'owner'),
    (b_owner, b_biz, 'bbb10000-0000-0000-0000-000000000001', 'Owner B', 'owner-b@ro.test', 'owner')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.accounts (id, business_id, code, name, type, is_active, currency)
    VALUES (b_acct, b_biz, '1000', 'B Cash', 'asset', true, 'NGN') ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.journal_entries (id, business_id, entry_number, description, status)
    VALUES (b_je, b_biz, 'JE-B-RO', 'B entry', 'posted') ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.journal_lines (business_id, journal_entry_id, account_id, debit, credit)
    VALUES (b_biz, b_je, b_acct, 5000000, 0);

  INSERT INTO public.reporting_structure (business_id, staff_id, manager_id, position_title, is_active, level)
    VALUES (b_biz, b_owner, NULL, 'CEO', true, 1);

  INSERT INTO public.strategic_objectives (id, business_id, title, level)
    VALUES (b_obj, b_biz, 'B Secret Objective', 'objective') ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.key_results (business_id, objective_id, title, target_value, start_value, current_value, weight)
    VALUES (b_biz, b_obj, 'B KR', 100, 0, 100, 1);

  INSERT INTO public.leave_types (id, business_id, code, name, days_per_year, is_active)
    VALUES (b_lt, b_biz, 'ANNUAL', 'Annual', 20, true) ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.leave_balances (staff_id, leave_type_id, year, total_days, used_days, pending_days)
    VALUES (b_owner, b_lt, EXTRACT(YEAR FROM NOW())::int, 20, 0, 0);

  INSERT INTO public.claims (id, business_id, claim_type, statement, status, severity)
    VALUES (b_claim, b_biz, 'RECOMMENDATION', 'B confidential recommendation', 'issued', 'warning')
    ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.saved_searches (id, user_id, business_id, name, entity_type, filters)
    VALUES (b_search, 'bbb10000-0000-0000-0000-000000000001', b_biz, 'B private search', 'contacts', '{}'::jsonb)
    ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.timesheets (id, business_id, staff_id, week_start, week_end, status)
    VALUES (b_timesheet, b_biz, b_owner, DATE '2026-01-05', DATE '2026-01-11', 'draft')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.time_off_requests (id, business_id, staff_id, leave_type, start_date, end_date, total_days, status)
    VALUES (b_timeoff, b_biz, b_owner, 'vacation', DATE '2026-03-01', DATE '2026-03-03', 3, 'pending')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.notifications (id, user_id, business_id, title, type, read)
    VALUES (b_notif, 'bbb10000-0000-0000-0000-000000000001', b_biz, 'B private notification', 'info', false)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.achievements (id, key, name, description, xp_reward)
    VALUES (ro_ach, 'ro_test_achievement', 'RO Test', 'ownership-closure fixture', 0)
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- ---------------------------------------------------------------------------
-- GROUP 1: anonymous and PUBLIC must not reach the internal mutators at all.
-- ---------------------------------------------------------------------------
DO $anon$
DECLARE
  v_sig text;
  v_sigs text[] := ARRAY[
    'public.get_account_balance(uuid)',
    'public.get_direct_reports(uuid)',
    'public.get_full_team(uuid)',
    'public.objective_progress(uuid)',
    'public.acknowledge_recommendation(uuid,uuid)',
    'public.set_recommendation_decision(uuid,boolean,uuid)',
    'public.mark_recommendation_acted(uuid,text,uuid)',
    'public.record_recommendation_outcome(uuid,jsonb)',
    'public.update_leave_balance(uuid,uuid,numeric,text)',
    'public.deny_time_off(uuid,text)',
    'public.submit_timesheet(uuid,uuid)',
    'public.increment_saved_search_use(uuid)',
    'public.mark_notification_read(uuid,uuid)',
    'public.award_xp(uuid,integer,text,text)',
    'public.unlock_achievement(uuid,uuid)',
    'public.update_streak(uuid)',
    'public.increment_user_learning(uuid,text)'
  ];
BEGIN
  FOREACH v_sig IN ARRAY v_sigs LOOP
    IF to_regprocedure(v_sig) IS NULL THEN
      RAISE EXCEPTION 'FAIL: % is not defined', v_sig;
    END IF;
    IF has_function_privilege('anon', v_sig, 'EXECUTE') THEN
      RAISE EXCEPTION 'FAIL: anon holds EXECUTE on %', v_sig;
    END IF;
  END LOOP;
  RAISE NOTICE 'ok: anon holds EXECUTE on none of the 17 internal RPCs';
END $anon$;

-- ---------------------------------------------------------------------------
-- GROUP 2: an authenticated member of tenant A cannot touch tenant B.
-- ---------------------------------------------------------------------------
SELECT tests.ro_set_user('aaa10000-0000-0000-0000-000000000001');
SET ROLE authenticated;

SELECT tests.ro_assert_denied(
  $q$ SELECT * FROM public.get_account_balance('bbb10000-0000-0000-0000-00000000b004'::uuid) $q$,
  'cross-tenant get_account_balance (financial read)');
SELECT tests.ro_assert_denied(
  $q$ SELECT * FROM public.get_direct_reports('bbb10000-0000-0000-0000-00000000b003'::uuid) $q$,
  'cross-tenant get_direct_reports (PII read)');
SELECT tests.ro_assert_denied(
  $q$ SELECT * FROM public.get_full_team('bbb10000-0000-0000-0000-00000000b003'::uuid) $q$,
  'cross-tenant get_full_team (PII read)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.objective_progress('bbb10000-0000-0000-0000-00000000b006'::uuid) $q$,
  'cross-tenant objective_progress (OKR read)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.acknowledge_recommendation('bbb10000-0000-0000-0000-00000000b008'::uuid, 'bbb10000-0000-0000-0000-00000000b003'::uuid) $q$,
  'cross-tenant acknowledge_recommendation (write)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.set_recommendation_decision('bbb10000-0000-0000-0000-00000000b008'::uuid, true, 'bbb10000-0000-0000-0000-00000000b003'::uuid) $q$,
  'cross-tenant set_recommendation_decision (write)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.increment_saved_search_use('bbb10000-0000-0000-0000-00000000b009'::uuid) $q$,
  'cross-tenant increment_saved_search_use (write)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.update_leave_balance('bbb10000-0000-0000-0000-00000000b003'::uuid, 'bbb10000-0000-0000-0000-00000000b007'::uuid, 7, 'approve') $q$,
  'cross-tenant update_leave_balance (HR write)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.deny_time_off('bbb10000-0000-0000-0000-00000000b00b'::uuid, 'attacker') $q$,
  'cross-tenant deny_time_off on a REAL tenant-B request (write)');

-- Every one of the 18 guarded RPCs is exercised cross-tenant (not a sample).
SELECT tests.ro_assert_denied(
  $q$ SELECT * FROM public.mark_recommendation_acted('bbb10000-0000-0000-0000-00000000b008'::uuid, 'create_task', gen_random_uuid()) $q$,
  'cross-tenant mark_recommendation_acted (write)');
SELECT tests.ro_assert_denied(
  $q$ SELECT * FROM public.record_recommendation_outcome('bbb10000-0000-0000-0000-00000000b008'::uuid, '{}'::jsonb) $q$,
  'cross-tenant record_recommendation_outcome (write)');
-- submit_timesheet is defense-in-depth: its own ownership guard is asserted by
-- the static verifier, and at runtime the nested (also-guarded)
-- recompute_timesheet_totals call raises before any write. This assertion proves
-- the EFFECT (no cross-tenant write), which is what matters.
SELECT tests.ro_assert_denied(
  $q$ SELECT * FROM public.submit_timesheet('bbb10000-0000-0000-0000-00000000b00a'::uuid, 'bbb10000-0000-0000-0000-00000000b003'::uuid) $q$,
  'cross-tenant submit_timesheet (write)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.recompute_timesheet_totals('bbb10000-0000-0000-0000-00000000b00a'::uuid) $q$,
  'cross-tenant recompute_timesheet_totals (write)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.mark_notification_read('bbb10000-0000-0000-0000-00000000b00c'::uuid, 'bbb10000-0000-0000-0000-000000000001'::uuid) $q$,
  'mark_notification_read on another user''s REAL notification (self-scope)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.award_xp('bbb10000-0000-0000-0000-000000000001'::uuid, 100, 'test') $q$,
  'award_xp for another user (self-scope)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.unlock_achievement('bbb10000-0000-0000-0000-000000000001'::uuid, 'bbb10000-0000-0000-0000-00000000c001'::uuid) $q$,
  'unlock_achievement for another user with a REAL achievement (self-scope)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.update_streak('bbb10000-0000-0000-0000-000000000001'::uuid) $q$,
  'update_streak for another user (self-scope)');
SELECT tests.ro_assert_denied(
  $q$ SELECT public.increment_user_learning('bbb10000-0000-0000-0000-000000000001'::uuid, 'suggestions_accepted') $q$,
  'increment_user_learning for another user (self-scope)');

RESET ROLE;

-- ---------------------------------------------------------------------------
-- GROUP 3: the guards did not over-restrict - the victim can still act on
-- their OWN resources (the same code path, legitimate tenant).
-- ---------------------------------------------------------------------------
SELECT tests.ro_set_user('bbb10000-0000-0000-0000-000000000001');
SET ROLE authenticated;

SELECT tests.ro_assert_ok(
  $q$ SELECT * FROM public.get_account_balance('bbb10000-0000-0000-0000-00000000b004'::uuid) $q$,
  'same-tenant get_account_balance still works');
SELECT tests.ro_assert_ok(
  $q$ SELECT public.objective_progress('bbb10000-0000-0000-0000-00000000b006'::uuid) $q$,
  'same-tenant objective_progress still works');
SELECT tests.ro_assert_ok(
  $q$ SELECT public.acknowledge_recommendation('bbb10000-0000-0000-0000-00000000b008'::uuid, 'bbb10000-0000-0000-0000-00000000b003'::uuid) $q$,
  'same-tenant acknowledge_recommendation still works');
SELECT tests.ro_assert_ok(
  $q$ SELECT public.update_leave_balance('bbb10000-0000-0000-0000-00000000b003'::uuid, 'bbb10000-0000-0000-0000-00000000b007'::uuid, 2, 'approve') $q$,
  'same-tenant update_leave_balance still works');

RESET ROLE;

-- ---------------------------------------------------------------------------
-- GROUP 4: service_role keeps the internal calls cron / Edge Functions use.
-- ---------------------------------------------------------------------------
SELECT tests.ro_assert_true(
  has_function_privilege('service_role', 'public.get_account_balance(uuid)', 'EXECUTE'),
  'service_role retains get_account_balance');
SELECT tests.ro_assert_true(
  has_function_privilege('service_role', 'public.update_leave_balance(uuid,uuid,numeric,text)', 'EXECUTE'),
  'service_role retains update_leave_balance');
SELECT tests.ro_assert_true(
  has_function_privilege('service_role', 'public.submit_timesheet(uuid,uuid)', 'EXECUTE'),
  'service_role retains submit_timesheet');

DO $done$ BEGIN RAISE NOTICE 'ALL CHECKS PASSED: resource-ownership authorization holds'; END $done$;

ROLLBACK;
