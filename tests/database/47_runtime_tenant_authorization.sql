-- ============================================================================
-- 44_runtime_tenant_authorization.sql — regression gate for the runtime
-- tenant-authorization closure (zzzzzzzzzzzzzzzzzzzzzzzzzzzz_...).
--
-- Locks the runtime-verified matrix for the functions that were executable by
-- `anon` (via the PUBLIC grant) and by any authenticated user with no tenant
-- check:
--   anon            -> DENIED (revoked, or guard fails closed)
--   cross-tenant    -> DENIED (assert_business_access raises 42501)
--   member (own)    -> ALLOWED (positive control)
--   service_role    -> ALLOWED (internal callers keep working)
--
-- NEGATIVE CONTROL: the guard is dropped at runtime and the cross-tenant read
-- must then SUCCEED, proving this test detects the vulnerability rather than
-- passing vacuously. The function is restored inside the same transaction.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/44_runtime_tenant_authorization.sql
-- ============================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.expect_denied_as(p_role text, p_sql text, p_desc text)
RETURNS void LANGUAGE plpgsql AS $$
DECLARE v_denied boolean := false; v_state text := '';
BEGIN
  BEGIN
    EXECUTE format('SET LOCAL ROLE %I', p_role);
    EXECUTE p_sql;
    RESET ROLE;
  EXCEPTION WHEN others THEN
    v_denied := true; v_state := SQLSTATE;
    RESET ROLE;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected denial but the call succeeded', p_desc;
  END IF;
  RAISE NOTICE 'ok (denied %): %', v_state, p_desc;
END $$;

CREATE OR REPLACE FUNCTION tests.expect_ok_as(p_role text, p_sql text, p_desc text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE format('SET LOCAL ROLE %I', p_role);
    EXECUTE p_sql;
    RESET ROLE;
  EXCEPTION WHEN others THEN
    RESET ROLE;
    RAISE EXCEPTION 'TEST FAIL: % -- expected success, got % : %', p_desc, SQLSTATE, SQLERRM;
  END;
  RAISE NOTICE 'ok (allowed): %', p_desc;
END $$;

-- Fixtures: tenant A (caller) and tenant B (victim).
INSERT INTO auth.users (id, email) VALUES
  ('c1000000-0000-0000-0000-00000000000a', 'triage-owner-a@t.test'),
  ('c1000000-0000-0000-0000-00000000000b', 'triage-owner-b@t.test')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.organizations (id, name) VALUES
  ('ccc10000-0000-0000-0000-00000000000a', 'Triage Org A'),
  ('ccc10000-0000-0000-0000-00000000000b', 'Triage Org B')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('c1111111-1111-1111-1111-111111111111', 'Triage Biz A', 'ccc10000-0000-0000-0000-00000000000a'),
  ('c2222222-2222-2222-2222-222222222222', 'Triage Biz B', 'ccc10000-0000-0000-0000-00000000000b')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active) VALUES
  ('c1000000-0000-0000-0000-00000000000a', 'c1111111-1111-1111-1111-111111111111', 'c1000000-0000-0000-0000-00000000000a', 'Triage A', 'triage-owner-a@t.test', 'owner', 'owner', true, true),
  ('c1000000-0000-0000-0000-00000000000b', 'c2222222-2222-2222-2222-222222222222', 'c1000000-0000-0000-0000-00000000000b', 'Triage B', 'triage-owner-b@t.test', 'owner', 'owner', true, true)
ON CONFLICT (id) DO NOTHING;

-- Victim data in tenant B.
INSERT INTO public.time_entries (id, business_id, staff_id, description, start_time, status, date, hours)
VALUES ('d7000000-0000-0000-0000-0000000000b1','c2222222-2222-2222-2222-222222222222','c1000000-0000-0000-0000-00000000000b','CONFIDENTIAL-B', now(), 'active', current_date, 1)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.incidents (id, business_id, title, severity, status, started_at)
VALUES ('d8000000-0000-0000-0000-0000000000b1','c2222222-2222-2222-2222-222222222222','B incident','high','open',now())
ON CONFLICT (id) DO NOTHING;
-- Caller's own data in tenant A (positive control).
INSERT INTO public.time_entries (id, business_id, staff_id, description, start_time, status, date, hours)
VALUES ('d7000000-0000-0000-0000-0000000000a1','c1111111-1111-1111-1111-111111111111','c1000000-0000-0000-0000-00000000000a','A own work', now(), 'active', current_date, 1)
ON CONFLICT (id) DO NOTHING;

-- ---- GROUP 1: anon is denied on every exposed function ----------------------
SELECT tests.expect_denied_as('anon', $q$SELECT public.get_active_time_entry('c1000000-0000-0000-0000-00000000000b'::uuid)$q$, 'anon get_active_time_entry');
SELECT tests.expect_denied_as('anon', $q$SELECT public.update_account_balances('d3000000-0000-0000-0000-0000000000b1'::uuid)$q$, 'anon update_account_balances');
SELECT tests.expect_denied_as('anon', $q$SELECT public.send_email_notification('d5000000-0000-0000-0000-0000000000b1'::uuid)$q$, 'anon send_email_notification');
SELECT tests.expect_denied_as('anon', $q$SELECT public.advance_incident('d8000000-0000-0000-0000-0000000000b1'::uuid,'open')$q$, 'anon advance_incident');
SELECT tests.expect_denied_as('anon', $q$SELECT public.send_notification('c1000000-0000-0000-0000-00000000000b'::uuid,'system','x','x','{}'::jsonb,'high')$q$, 'anon send_notification');
SELECT tests.expect_denied_as('anon', $q$SELECT public.check_api_key_usage('c1000000-0000-0000-0000-00000000000b'::uuid)$q$, 'anon check_api_key_usage');

-- ---- GROUP 2: a cross-tenant authenticated caller is denied -----------------
SELECT set_config('request.jwt.claims', json_build_object('sub','c1000000-0000-0000-0000-00000000000a','role','authenticated')::text, true);
SELECT tests.expect_denied_as('authenticated', $q$SELECT public.get_active_time_entry('c1000000-0000-0000-0000-00000000000b'::uuid)$q$, 'cross-tenant get_active_time_entry');
SELECT tests.expect_denied_as('authenticated', $q$SELECT public.advance_incident('d8000000-0000-0000-0000-0000000000b1'::uuid,'open')$q$, 'cross-tenant advance_incident');
SELECT tests.expect_denied_as('authenticated', $q$SELECT public.update_account_balances('d3000000-0000-0000-0000-0000000000b1'::uuid)$q$, 'cross-tenant update_account_balances (revoked)');

-- ---- GROUP 3: positive controls ---------------------------------------------
SELECT tests.expect_ok_as('authenticated', $q$SELECT * FROM public.get_active_time_entry('c1000000-0000-0000-0000-00000000000a'::uuid)$q$, 'member reads own time entry');
-- service_role still reaches the internal function.
SELECT tests.expect_ok_as('service_role', $q$SELECT public.update_account_balances('d3000000-0000-0000-0000-0000000000b1'::uuid)$q$, 'service_role update_account_balances');

-- ---- GROUP 4: internal-only writers are not anon-reachable ------------------
SELECT tests.expect_denied_as('anon', $q$SELECT public.provision_sso_user('c1000000-0000-0000-0000-00000000000b'::uuid,'p','a@b.test','n','{}'::jsonb)$q$, 'anon provision_sso_user');
SELECT tests.expect_denied_as('anon', $q$SELECT public.update_sso_session('c1000000-0000-0000-0000-00000000000b'::uuid,'c1000000-0000-0000-0000-00000000000b'::uuid,'p','a','b','c',1)$q$, 'anon update_sso_session');
SELECT tests.expect_denied_as('anon', $q$SELECT public.mark_automation_run_success('c1000000-0000-0000-0000-00000000000b'::uuid)$q$, 'anon mark_automation_run_success');
SELECT tests.expect_denied_as('anon', $q$SELECT public.record_outcome('c1000000-0000-0000-0000-00000000000b'::uuid,'{}'::jsonb)$q$, 'anon record_outcome');
SELECT tests.expect_denied_as('anon', $q$SELECT public.generate_reporting_update('c1000000-0000-0000-0000-00000000000b'::uuid,current_date)$q$, 'anon generate_reporting_update');

-- ---- GROUP 4a: internal integrity/pricing helpers are not client-callable --
SELECT tests.expect_denied_as('anon', $q$SELECT public.integrity_dependency_exists('00000000-0000-0000-0000-000000000000'::uuid)$q$, 'anon internal integrity dependency probe');
SELECT tests.expect_denied_as('authenticated', $q$SELECT public.integrity_dependency_exists('00000000-0000-0000-0000-000000000000'::uuid)$q$, 'authenticated internal integrity dependency probe');
SELECT tests.expect_denied_as('anon', $q$SELECT public.plan_price_usd_cents('starter','monthly')$q$, 'anon internal USD pricing helper');
SELECT tests.expect_denied_as('authenticated', $q$SELECT public.plan_price_usd_cents('starter','monthly')$q$, 'authenticated internal USD pricing helper');
SELECT tests.expect_ok_as('service_role', $q$SELECT public.integrity_dependency_exists('00000000-0000-0000-0000-000000000000'::uuid)$q$, 'service_role internal integrity dependency probe');
SELECT tests.expect_ok_as('anon', $q$SELECT public.get_public_country_options()$q$, 'anon reads public country options');
SELECT tests.expect_ok_as('anon', $q$SELECT public.get_public_regional_pricing('NG','monthly')$q$, 'anon reads public regional pricing');

-- ---- GROUP 4b: legacy bootstrap + golden seeders are not anon/authenticated --
SELECT tests.expect_denied_as('anon', $q$SELECT * FROM public.bootstrap_business('x','y','z@evil.test','h')$q$, 'anon legacy bootstrap_business');
SELECT tests.expect_denied_as('authenticated', $q$SELECT * FROM public.bootstrap_business('x','y','z@evil.test','h')$q$, 'authenticated legacy bootstrap_business');
SELECT tests.expect_denied_as('anon', $q$SELECT public.seed_golden_dataset('A_healthy')$q$, 'anon seed_golden_dataset');
SELECT tests.expect_denied_as('authenticated', $q$SELECT public.seed_golden_dataset('A_healthy')$q$, 'authenticated seed_golden_dataset');
SELECT tests.expect_denied_as('anon', $q$SELECT public.record_otp_verification('any-pin',true)$q$, 'anon record_otp_verification');
SELECT tests.expect_denied_as('authenticated', $q$SELECT public.record_otp_verification('any-pin',true)$q$, 'authenticated record_otp_verification');

-- ---- GROUP 5: NEGATIVE CONTROL ----------------------------------------------
-- Drop the guard; the cross-tenant read must then succeed.
CREATE OR REPLACE FUNCTION public.get_active_time_entry(p_staff_id uuid)
RETURNS TABLE(id uuid, description text, start_time timestamptz, task_id uuid, project_id uuid)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','auth','storage','pg_temp' AS $nc$
BEGIN
  RETURN QUERY SELECT te.id, te.description, te.start_time, te.task_id, te.project_id
  FROM public.time_entries te
  WHERE te.staff_id = p_staff_id AND te.end_time IS NULL
  ORDER BY te.start_time DESC LIMIT 1;
END $nc$;
SELECT tests.expect_ok_as('authenticated', $q$SELECT * FROM public.get_active_time_entry('c1000000-0000-0000-0000-00000000000b'::uuid)$q$, 'NEGATIVE CONTROL: unguarded cross-tenant read succeeds');
-- Restore the guarded version.
CREATE OR REPLACE FUNCTION public.get_active_time_entry(p_staff_id uuid)
RETURNS TABLE(id uuid, description text, start_time timestamptz, task_id uuid, project_id uuid)
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','auth','storage','pg_temp' AS $rg$
DECLARE v_biz uuid;
BEGIN
  SELECT s.business_id INTO v_biz FROM public.staff s WHERE s.id = p_staff_id;
  PERFORM public.assert_business_access(v_biz);
  RETURN QUERY SELECT te.id, te.description, te.start_time, te.task_id, te.project_id
  FROM public.time_entries te
  WHERE te.staff_id = p_staff_id AND te.end_time IS NULL
  ORDER BY te.start_time DESC LIMIT 1;
END $rg$;
SELECT tests.expect_denied_as('authenticated', $q$SELECT * FROM public.get_active_time_entry('c1000000-0000-0000-0000-00000000000b'::uuid)$q$, 'restored guard denies cross-tenant read again');

ROLLBACK;
