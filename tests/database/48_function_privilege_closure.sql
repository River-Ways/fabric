-- ============================================================================
-- 48_function_privilege_closure.sql — effective-privilege post-condition gate.
--
-- Safeguard 1 + 2 of the runtime-triage closeout: ordering alone does not prove
-- a revoke survives. `execute_business_workflow_core` was revoked by its own
-- migration and then silently re-granted to `authenticated` by a later blanket
-- `GRANT EXECUTE ON ALL FUNCTIONS` — the same class the 2026-08-23 lesson names.
--
-- This asserts the EFFECTIVE privilege (has_function_privilege, which folds in
-- grants inherited via PUBLIC) for every function the runtime closure touched.
-- If any later migration re-grants one of these, this gate fails even when the
-- closure file still exists and still sorts last.
--
--   internal_only : anon=false, authenticated=false, service_role=true
--   guarded       : anon=false, authenticated=true
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/48_function_privilege_closure.sql
-- ============================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

DROP TABLE IF EXISTS _priv_expected;
CREATE TEMP TABLE _priv_expected(
  fn text, args text, kind text, want_anon boolean, want_auth boolean, want_service boolean
);
-- args NULL => every overload of the name must satisfy the expectation;
-- args set  => only that overload is checked (used where overloads differ).
INSERT INTO _priv_expected VALUES
  -- internal-only: revoked from PUBLIC/anon/authenticated, service_role retained
  ('update_account_balances',NULL,'internal', false,false,true),
  ('send_email_notification',NULL,'internal', false,false,true),
  ('trigger_escalation',NULL,'internal', false,false,true),
  ('check_api_key_usage',NULL,'internal', false,false,true),
  ('provision_sso_user',NULL,'internal', false,false,true),
  ('update_sso_session',NULL,'internal', false,false,true),
  ('record_check',NULL,'internal', false,false,true),
  ('record_heartbeat',NULL,'internal', false,false,true),
  ('record_outcome',NULL,'internal', false,false,true),
  ('generate_reporting_update',NULL,'internal', false,false,true),
  ('mark_automation_run_success',NULL,'internal', false,false,true),
  ('mark_automation_run_failed',NULL,'internal', false,false,true),
  ('increment_automation_stats',NULL,'internal', false,false,true),
  ('advance_action_step',NULL,'internal', false,false,true),
  ('page_platform_oncall',NULL,'internal', false,false,true),
  ('run_workflows_for_business_event',NULL,'internal', false,false,true),
  ('handler_operational_intelligence_event',NULL,'internal', false,false,true),
  ('execute_business_workflow_core',NULL,'internal', false,false,true),
  ('integrity_dependency_exists','p_dependency_id uuid','internal', false,false,true),
  ('plan_price_usd_cents','p_plan_code text, p_billing_cycle text','internal', false,false,true),
  ('seed_golden_dataset',NULL,'internal', false,false,true),
  ('cleanup_golden_datasets',NULL,'internal', false,false,true),
  ('record_otp_verification',NULL,'internal', false,false,true),
  ('update_sms_status',NULL,'internal', false,false,true),
  -- legacy unguarded overload: service-only
  ('bootstrap_business','p_business_name text, p_owner_name text, p_email text, p_password_hash text','internal', false,false,true),
  -- hardened overload: authenticated member path retained, anon revoked
  ('bootstrap_business','p_business_name text, p_staff_full_name text, p_user_id uuid','guarded', false,true,true),
  -- guarded: anon revoked, authenticated member path retained
  ('get_active_time_entry',NULL,'guarded', false,true,true),
  ('advance_incident',NULL,'guarded', false,true,true),
  ('advance_migration',NULL,'guarded', false,true,true),
  ('send_notification',NULL,'guarded', false,true,true),
  ('update_user_engagement',NULL,'guarded', false,true,true);

-- Fail if an expected function is missing from the schema entirely.
DO $$
DECLARE r record; v_missing int := 0;
BEGIN
  FOR r IN SELECT DISTINCT fn FROM _priv_expected LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
                    WHERE n.nspname='public' AND p.proname=r.fn) THEN
      RAISE EXCEPTION 'TEST FAIL: expected function public.% is missing', r.fn;
    END IF;
  END LOOP;
END $$;

-- Assert effective privileges per overload. Every overload of an expected name
-- must satisfy the expectation (a re-grant to any overload fails the gate).
DO $$
DECLARE r record; e record; v_fail int := 0; v_note text; v_found int;
BEGIN
  FOR e IN SELECT * FROM _priv_expected LOOP
    v_found := 0;
    FOR r IN
      SELECT p.oid,
             has_function_privilege('anon', p.oid, 'EXECUTE')          AS a,
             has_function_privilege('authenticated', p.oid, 'EXECUTE') AS u,
             has_function_privilege('service_role', p.oid, 'EXECUTE')  AS s,
             pg_get_function_identity_arguments(p.oid)                 AS args
      FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname='public' AND p.proname = e.fn
        AND (e.args IS NULL OR pg_get_function_identity_arguments(p.oid) = e.args)
    LOOP
      v_found := v_found + 1;
      IF r.a <> e.want_anon OR r.u <> e.want_auth OR r.s <> e.want_service THEN
        v_fail := v_fail + 1;
        v_note := format('public.%s(%s): anon=%s want=%s, authenticated=%s want=%s, service_role=%s want=%s',
          e.fn, r.args, r.a, e.want_anon, r.u, e.want_auth, r.s, e.want_service);
        RAISE WARNING 'PRIVILEGE DRIFT: %', v_note;
      ELSE
        RAISE NOTICE 'ok [%s]: public.%s(%s)', e.kind, e.fn, r.args;
      END IF;
    END LOOP;
    IF v_found = 0 THEN
      v_fail := v_fail + 1;
      RAISE WARNING 'PRIVILEGE DRIFT: expected overload public.%s(%s) not found', e.fn, coalesce(e.args,'*');
    END IF;
  END LOOP;
  IF v_fail > 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % function privilege expectation(s) not met', v_fail;
  END IF;
END $$;

ROLLBACK;
