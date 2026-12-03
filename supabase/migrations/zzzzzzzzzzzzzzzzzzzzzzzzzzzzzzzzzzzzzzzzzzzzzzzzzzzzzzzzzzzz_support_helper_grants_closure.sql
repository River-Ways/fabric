-- ============================================================================
-- Support Command Centre — helper grant closure
-- ============================================================================
-- `998_create_all_missing_tables.sql` ends with
--   GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated
-- and sorts AFTER every timestamped migration. A revoke inside
-- 20261202140000_support_command_centre.sql therefore cannot hold on a fresh
-- chain: authenticated would regain EXECUTE on the internal helpers, and a
-- member could call support_seed_defaults(other_business) or
-- support_notify_roles(other_business, …) directly.
--
-- This file sorts last. It re-asserts the public API surface and removes the
-- internal helpers from every client role. The helpers remain executable by
-- the SECURITY DEFINER API (which runs as the owner) and by service_role.
-- ============================================================================

DO $supporthelperclosure$
DECLARE
  r record;
  v_public text[] := ARRAY[
    'support_case_create','support_case_update','support_case_transition',
    'support_case_assign','support_case_escalate','support_case_board',
    'support_case_detail','support_case_journey','support_case_advance_stage',
    'support_case_link','support_case_create_task','support_case_config',
    'support_upsert_status','support_delete_status','support_upsert_priority',
    'support_upsert_sla_policy','support_upsert_journey_stage','support_insights',
    'support_ai_suggest','support_apply_suggestion','support_dismiss_suggestion','support_case_reply'
  ];
BEGIN
  FOR r IN
    SELECT p.oid::regprocedure AS sig, p.proname AS name
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname LIKE 'support\_%' ESCAPE '\'
  LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', r.sig);
    IF r.name = ANY(v_public) THEN
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', r.sig);
    ELSE
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', r.sig);
    END IF;
  END LOOP;

  -- Legacy helpers.
  -- `get_ticket_with_replies` is tenant-guarded by
  -- 20260902100050_harden_remaining_cross_tenant_rpcs.sql and may stay
  -- available to signed-in members.
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'get_ticket_with_replies'
  LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', r.sig);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated, service_role', r.sig);
  END LOOP;

  -- `get_ticket_stats` aggregates across ALL businesses and was explicitly
  -- revoked from authenticated by 20260902094500. `log_ticket_activity`
  -- accepts an arbitrary ticket id without a tenant check. Both stay
  -- server-only; re-granting them here would undo the earlier restriction.
  FOR r IN
    SELECT p.oid::regprocedure AS sig
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname IN ('get_ticket_stats', 'log_ticket_activity')
  LOOP
    EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', r.sig);
    EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', r.sig);
  END LOOP;
END
$supporthelperclosure$;

NOTIFY pgrst, 'reload schema';
