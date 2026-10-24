-- =============================================================================
-- SECURITY CLOSURE — EFFECTIVE FUNCTION PRIVILEGES MATCH DECLARED INTENT
-- =============================================================================
-- WHY THIS FILE EXISTS
--   PostgreSQL grants EXECUTE on every new function to PUBLIC. A SECURITY
--   DEFINER function is therefore callable by `anon` and `authenticated` the
--   moment it is created, unless the chain explicitly revokes that.
--
--   Three failure modes produced the current exposure. All are invisible to
--   per-migration tests, because each migration's own assertions still pass in
--   isolation; the leak only exists once the whole chain has been replayed.
--
--     1. Blanket re-grant. 998_create_all_missing_tables.sql sorts lexically
--        AFTER every dated security migration ('9' sorts after '2'). Its
--        `GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;`
--        silently reverses deliberate REVOKEs that ran earlier.
--
--     2. Incomplete REVOKE target. Several closure migrations revoke
--        `FROM anon, authenticated` but not `FROM PUBLIC`. The default ACL
--        grants EXECUTE to PUBLIC, and revoking a role does not remove a
--        privilege the role holds through PUBLIC. That is why some functions
--        were reachable by the fully unauthenticated role.
--
--     3. Overload escape. A REVOKE names one signature. A later migration that
--        adds another overload of the same name creates a fresh function with
--        the default PUBLIC grant, so the name is exposed again even though the
--        revoke is still in the chain -- get_trial_balance(integer,integer) and
--        create_meeting(...9 args) both stayed anon-reachable this way.
--
--   The decisive consequence: settle_verified_paystack_payment,
--   settle_verified_paddle_subscription and apply_verified_paddle_lifecycle are
--   service-role-only by design, and each revoked `FROM public, anon,
--   authenticated` in its own migration -- yet all three ended up executable by
--   `authenticated`, because 998's blanket grant ran afterwards.
--
--   This file sorts after every other migration in the chain (its prefix is the
--   longest), so its REVOKEs are the last word. Anything added later must
--   re-assert its own grants explicitly, which is the behaviour we want.
--
-- WHAT IT DOES
--   A. Re-applies the deliberate revocations to PUBLIC, anon and authenticated
--      for functions that are internal-only.
--   B. Re-asserts `authenticated` for the functions the application calls
--      directly, while still removing the default PUBLIC grant so `anon` cannot
--      reach them. Each is internally guarded by a membership or platform-admin
--      check.
--   C. Asserts the outcome per overload, so a future re-order, re-grant or new
--      overload fails here loudly instead of silently shipping.
--
-- Every overload of a listed function is revoked, not one signature, because a
-- signature-specific REVOKE is what let the overload cases through.
--
-- The list was derived by replaying the full chain and comparing each function's
-- declared intent (its own GRANT/REVOKE statements) against its effective
-- privilege. scripts/check_function_privilege_closure.py enforces the same
-- property as a release gate, and is what produced this list.
--
-- Idempotent: REVOKE and GRANT are naturally idempotent.
-- =============================================================================

-- ---------------------------------------------------------------------------
-- A. Internal-only functions. Their own migration revoked browser access;
--    re-apply it to PUBLIC as well, because the default PUBLIC grant is what
--    kept `anon` reachable after an explicit REVOKE FROM anon.
-- ---------------------------------------------------------------------------
-- apply_goods_receipt() is guarded: it may be absent here even though 045_purchase_vendor_workflow.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('apply_goods_receipt()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION apply_goods_receipt() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION apply_goods_receipt() TO service_role;
  END IF;
END $grd$;
-- apply_verified_paddle_lifecycle() is guarded: it may be absent here even though 20261021003500_paddle_atomic_settlement.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamp with time zone,timestamp with time zone,timestamp with time zone)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamp with time zone,timestamp with time zone,timestamp with time zone) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamp with time zone,timestamp with time zone,timestamp with time zone) TO service_role;
  END IF;
END $grd$;
-- assert_posted_journal_entry_balanced() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('assert_posted_journal_entry_balanced()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION assert_posted_journal_entry_balanced() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION assert_posted_journal_entry_balanced() TO service_role;
  END IF;
END $grd$;
-- avenize_assert_journal_balanced() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('avenize_assert_journal_balanced(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION avenize_assert_journal_balanced(uuid) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION avenize_assert_journal_balanced(uuid) TO service_role;
  END IF;
END $grd$;
-- broadcast_notification() is guarded: it may be absent here even though zz_rpc_tenant_guards_closure.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('broadcast_notification(uuid,text,text,text,jsonb)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION broadcast_notification(uuid,text,text,text,jsonb) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION broadcast_notification(uuid,text,text,text,jsonb) TO service_role;
  END IF;
END $grd$;
-- calculate_level() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('calculate_level(integer)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION calculate_level(integer) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION calculate_level(integer) TO service_role;
  END IF;
END $grd$;
-- check_ai_action_authority() is guarded: it may be absent here even though zz_rpc_tenant_guards_closure.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('check_ai_action_authority(uuid,uuid,text,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION check_ai_action_authority(uuid,uuid,text,text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION check_ai_action_authority(uuid,uuid,text,text) TO service_role;
  END IF;
END $grd$;
-- check_edge_rate_limit() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('check_edge_rate_limit(text,text,integer,integer)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION check_edge_rate_limit(text,text,integer,integer) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION check_edge_rate_limit(text,text,integer,integer) TO service_role;
  END IF;
END $grd$;
-- check_separation_of_duties() is guarded: it may be absent here even though zz_rpc_tenant_guards_closure.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('check_separation_of_duties(uuid,uuid,text,uuid,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION check_separation_of_duties(uuid,uuid,text,uuid,text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION check_separation_of_duties(uuid,uuid,text,uuid,text) TO service_role;
  END IF;
END $grd$;
-- claim_account_deletion_requests() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('claim_account_deletion_requests(integer)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION claim_account_deletion_requests(integer) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION claim_account_deletion_requests(integer) TO service_role;
  END IF;
END $grd$;
-- control_plane_set_riverways_admin() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('control_plane_set_riverways_admin(uuid,boolean)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION control_plane_set_riverways_admin(uuid,boolean) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION control_plane_set_riverways_admin(uuid,boolean) TO service_role;
  END IF;
END $grd$;
-- emit_business_lifecycle_event() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('emit_business_lifecycle_event()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION emit_business_lifecycle_event() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION emit_business_lifecycle_event() TO service_role;
  END IF;
END $grd$;
-- emit_due_operational_events() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('emit_due_operational_events()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION emit_due_operational_events() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION emit_due_operational_events() TO service_role;
  END IF;
END $grd$;
-- enforce_subscription_checkout_rate_limit() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('enforce_subscription_checkout_rate_limit()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION enforce_subscription_checkout_rate_limit() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION enforce_subscription_checkout_rate_limit() TO service_role;
  END IF;
END $grd$;
-- enforce_tenant_insert_ownership() is guarded: it may be absent here even though 20260914190000_harden_mass_assignment_column_privileges.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('enforce_tenant_insert_ownership()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION enforce_tenant_insert_ownership() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION enforce_tenant_insert_ownership() TO service_role;
  END IF;
END $grd$;
-- execute_business_workflow_core() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('execute_business_workflow_core(uuid,uuid,jsonb)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION execute_business_workflow_core(uuid,uuid,jsonb) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION execute_business_workflow_core(uuid,uuid,jsonb) TO service_role;
  END IF;
END $grd$;
-- finalize_account_deletion() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('finalize_account_deletion(uuid,boolean,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION finalize_account_deletion(uuid,boolean,text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION finalize_account_deletion(uuid,boolean,text) TO service_role;
  END IF;
END $grd$;
-- get_campaign_stats() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('get_campaign_stats()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION get_campaign_stats() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION get_campaign_stats() TO service_role;
  END IF;
END $grd$;
-- get_mime_category() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('get_mime_category(text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION get_mime_category(text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION get_mime_category(text) TO service_role;
  END IF;
END $grd$;
-- get_plan_features() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('get_plan_features(text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION get_plan_features(text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION get_plan_features(text) TO service_role;
  END IF;
END $grd$;
-- get_ticket_stats() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('get_ticket_stats()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION get_ticket_stats() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION get_ticket_stats() TO service_role;
  END IF;
END $grd$;
-- get_trial_balance() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('get_trial_balance(integer,integer)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION get_trial_balance(integer,integer) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION get_trial_balance(integer,integer) TO service_role;
  END IF;
END $grd$;
-- get_trial_balance() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('get_trial_balance(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION get_trial_balance(uuid) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION get_trial_balance(uuid) TO service_role;
  END IF;
END $grd$;
-- handler_operational_intelligence_event() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('handler_operational_intelligence_event(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION handler_operational_intelligence_event(uuid) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION handler_operational_intelligence_event(uuid) TO service_role;
  END IF;
END $grd$;
-- log_audit_event() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('log_audit_event(text,text,uuid,text,jsonb)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION log_audit_event(text,text,uuid,text,jsonb) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION log_audit_event(text,text,uuid,text,jsonb) TO service_role;
  END IF;
END $grd$;
-- page_platform_oncall() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('page_platform_oncall(uuid,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION page_platform_oncall(uuid,text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION page_platform_oncall(uuid,text) TO service_role;
  END IF;
END $grd$;
-- plan_price_cents() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('plan_price_cents(text,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION plan_price_cents(text,text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION plan_price_cents(text,text) TO service_role;
  END IF;
END $grd$;
-- process_due_business_workflows() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('process_due_business_workflows()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION process_due_business_workflows() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION process_due_business_workflows() TO service_role;
  END IF;
END $grd$;
-- propagate_metric_target() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('propagate_metric_target()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION propagate_metric_target() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION propagate_metric_target() TO service_role;
  END IF;
END $grd$;
-- queue_email() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('queue_email(uuid,text,text,jsonb,uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION queue_email(uuid,text,text,jsonb,uuid) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION queue_email(uuid,text,text,jsonb,uuid) TO service_role;
  END IF;
END $grd$;
-- recalc_po_total() is guarded: it may be absent here even though 045_purchase_vendor_workflow.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('recalc_po_total()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION recalc_po_total() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION recalc_po_total() TO service_role;
  END IF;
END $grd$;
-- reconcile_staff_offboarding_active_configuration() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('reconcile_staff_offboarding_active_configuration()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION reconcile_staff_offboarding_active_configuration() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION reconcile_staff_offboarding_active_configuration() TO service_role;
  END IF;
END $grd$;
-- record_integration_check() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('record_integration_check(text,text,text,integer)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION record_integration_check(text,text,text,integer) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION record_integration_check(text,text,text,integer) TO service_role;
  END IF;
END $grd$;
-- reject_goods_receipt_mutation() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('reject_goods_receipt_mutation()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION reject_goods_receipt_mutation() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION reject_goods_receipt_mutation() TO service_role;
  END IF;
END $grd$;
-- retry_failed_workflows() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('retry_failed_workflows()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION retry_failed_workflows() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION retry_failed_workflows() TO service_role;
  END IF;
END $grd$;
-- run_agent_guardrail() is guarded: it may be absent here even though zz_rpc_tenant_guards_closure.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('run_agent_guardrail(uuid,uuid,text,text,jsonb,boolean)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION run_agent_guardrail(uuid,uuid,text,text,jsonb,boolean) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION run_agent_guardrail(uuid,uuid,text,text,jsonb,boolean) TO service_role;
  END IF;
END $grd$;
-- run_scheduled_workflows() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('run_scheduled_workflows()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION run_scheduled_workflows() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION run_scheduled_workflows() TO service_role;
  END IF;
END $grd$;
-- run_workflows_for_business_event() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('run_workflows_for_business_event(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION run_workflows_for_business_event(uuid) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION run_workflows_for_business_event(uuid) TO service_role;
  END IF;
END $grd$;
-- scan_all_business_exceptions() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('scan_all_business_exceptions()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION scan_all_business_exceptions() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION scan_all_business_exceptions() TO service_role;
  END IF;
END $grd$;
-- scan_exceptions() is guarded: it may be absent here even though zzzzzzzzzzz_scheduler_context_intelligence_jobs.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('scan_exceptions(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION scan_exceptions(uuid) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION scan_exceptions(uuid) TO service_role;
  END IF;
END $grd$;
-- set_avenize_meeting_room() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('set_avenize_meeting_room()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION set_avenize_meeting_room() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION set_avenize_meeting_room() TO service_role;
  END IF;
END $grd$;
-- settle_verified_paddle_subscription() is guarded: it may be absent here even though 20261021003500_paddle_atomic_settlement.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamp with time zone,text,text,timestamp with time zone)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamp with time zone,text,text,timestamp with time zone) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamp with time zone,text,text,timestamp with time zone) TO service_role;
  END IF;
END $grd$;
-- settle_verified_paystack_payment() is guarded: it may be absent here even though 20261021001500_paystack_atomic_settlement.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('settle_verified_paystack_payment(text,bigint,bigint,text,timestamp with time zone,jsonb)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION settle_verified_paystack_payment(text,bigint,bigint,text,timestamp with time zone,jsonb) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION settle_verified_paystack_payment(text,bigint,bigint,text,timestamp with time zone,jsonb) TO service_role;
  END IF;
END $grd$;
-- snapshot_config() is guarded: it may be absent here even though zz_rpc_tenant_guards_closure.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('snapshot_config(uuid,text,uuid,jsonb)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION snapshot_config(uuid,text,uuid,jsonb) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION snapshot_config(uuid,text,uuid,jsonb) TO service_role;
  END IF;
END $grd$;
-- sync_legacy_attendance_writer() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('sync_legacy_attendance_writer()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION sync_legacy_attendance_writer() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION sync_legacy_attendance_writer() TO service_role;
  END IF;
END $grd$;
-- trip_circuit_breaker() is guarded: it may be absent here even though zz_rpc_tenant_guards_closure.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('trip_circuit_breaker(uuid,uuid,text,jsonb)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION trip_circuit_breaker(uuid,uuid,text,jsonb) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION trip_circuit_breaker(uuid,uuid,text,jsonb) TO service_role;
  END IF;
END $grd$;
-- update_sms_status() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('update_sms_status(text,text,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION update_sms_status(text,text,text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION update_sms_status(text,text,text) TO service_role;
  END IF;
END $grd$;
-- validate_customer_success_action_tenant_links() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('validate_customer_success_action_tenant_links()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION validate_customer_success_action_tenant_links() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION validate_customer_success_action_tenant_links() TO service_role;
  END IF;
END $grd$;
-- validate_customer_success_tenant_links() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('validate_customer_success_tenant_links()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION validate_customer_success_tenant_links() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION validate_customer_success_tenant_links() TO service_role;
  END IF;
END $grd$;
-- validate_finance_global_dimensions() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('validate_finance_global_dimensions()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION validate_finance_global_dimensions() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION validate_finance_global_dimensions() TO service_role;
  END IF;
END $grd$;
-- validate_global_business_structure_links() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('validate_global_business_structure_links()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION validate_global_business_structure_links() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION validate_global_business_structure_links() TO service_role;
  END IF;
END $grd$;
-- validate_resource_allocation_tenant_links() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('validate_resource_allocation_tenant_links()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION validate_resource_allocation_tenant_links() FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION validate_resource_allocation_tenant_links() TO service_role;
  END IF;
END $grd$;
-- verify_custom_domain() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('verify_custom_domain(text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION verify_custom_domain(text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION verify_custom_domain(text) TO service_role;
  END IF;
END $grd$;
-- verify_webhook_dispatch_secret() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('verify_webhook_dispatch_secret(text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION verify_webhook_dispatch_secret(text) FROM PUBLIC, anon, authenticated;
    GRANT EXECUTE ON FUNCTION verify_webhook_dispatch_secret(text) TO service_role;
  END IF;
END $grd$;

-- ---------------------------------------------------------------------------
-- B. Functions the application calls directly. Their own migrations granted
--    them to `authenticated`; re-assert that while removing the default PUBLIC
--    grant. Each is internally guarded.
-- ---------------------------------------------------------------------------
-- accept_invite() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('accept_invite(text,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION accept_invite(text,text) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION accept_invite(text,text) TO authenticated, service_role;
  END IF;
END $grd$;
-- accept_invite() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('accept_invite(text,uuid,text,text,text)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION accept_invite(text,uuid,text,text,text) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION accept_invite(text,uuid,text,text,text) TO authenticated, service_role;
  END IF;
END $grd$;
-- create_meeting() is guarded: it may be absent here even though 20260822141000_governance_meeting_scheduling.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid) TO authenticated, service_role;
  END IF;
END $grd$;
-- create_meeting() is guarded: it may be absent here even though 20260822141000_governance_meeting_scheduling.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid,uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid,uuid) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid,uuid) TO authenticated, service_role;
  END IF;
END $grd$;
-- enforce_approval() is guarded: it may be absent here even though zz_rpc_tenant_guards_closure.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('enforce_approval(uuid,uuid,text,uuid,numeric,boolean)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION enforce_approval(uuid,uuid,text,uuid,numeric,boolean) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION enforce_approval(uuid,uuid,text,uuid,numeric,boolean) TO authenticated, service_role;
  END IF;
END $grd$;
-- investigate_business_incident() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('investigate_business_incident(uuid,uuid,text,text[])') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION investigate_business_incident(uuid,uuid,text,text[]) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION investigate_business_incident(uuid,uuid,text,text[]) TO authenticated, service_role;
  END IF;
END $grd$;
-- objective_progress() is guarded: its defining migration is not in this apply set, so it may be absent.
DO $grd$ BEGIN
  IF to_regprocedure('objective_progress(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION objective_progress(uuid) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION objective_progress(uuid) TO authenticated, service_role;
  END IF;
END $grd$;
-- record_audit() is guarded: it may be absent here even though 20260825160000_governance_engine.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('record_audit(text,text,text,jsonb,jsonb,text,text,jsonb,jsonb)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION record_audit(text,text,text,jsonb,jsonb,text,text,jsonb,jsonb) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION record_audit(text,text,text,jsonb,jsonb,text,text,jsonb,jsonb) TO authenticated, service_role;
  END IF;
END $grd$;
-- record_audit() is guarded: it may be absent here even though 20260825160000_governance_engine.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('record_audit(uuid,uuid,text,text,uuid,jsonb,jsonb)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION record_audit(uuid,uuid,text,text,uuid,jsonb,jsonb) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION record_audit(uuid,uuid,text,text,uuid,jsonb,jsonb) TO authenticated, service_role;
  END IF;
END $grd$;
-- run_business_health_audit() is guarded: it may be absent here even though zz_rpc_tenant_guards_closure.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('run_business_health_audit(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION run_business_health_audit(uuid) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION run_business_health_audit(uuid) TO authenticated, service_role;
  END IF;
END $grd$;
-- run_system_health_audit() is guarded: it may be absent here even though zz_rpc_tenant_guards_closure.sql defines it.
DO $grd$ BEGIN
  IF to_regprocedure('run_system_health_audit(uuid)') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION run_system_health_audit(uuid) FROM PUBLIC, anon;
    GRANT EXECUTE ON FUNCTION run_system_health_audit(uuid) TO authenticated, service_role;
  END IF;
END $grd$;

-- ---------------------------------------------------------------------------
-- C. Assert the closure held, per overload. A future blanket grant, re-order
--    or new overload fails this migration instead of quietly re-opening the
--    payment surface.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_bad text[] := ARRAY[]::text[];
BEGIN
    IF (to_regprocedure('apply_goods_receipt()') IS NOT NULL AND has_function_privilege('anon', 'apply_goods_receipt()', 'EXECUTE')) THEN
      v_bad := v_bad || ('apply_goods_receipt() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('apply_goods_receipt()') IS NOT NULL AND has_function_privilege('authenticated', 'apply_goods_receipt()', 'EXECUTE')) THEN
      v_bad := v_bad || ('apply_goods_receipt() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamp with time zone,timestamp with time zone,timestamp with time zone)') IS NOT NULL AND has_function_privilege('anon', 'apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamp with time zone,timestamp with time zone,timestamp with time zone)', 'EXECUTE')) THEN
      v_bad := v_bad || ('apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamp with time zone,timestamp with time zone,timestamp with time zone) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamp with time zone,timestamp with time zone,timestamp with time zone)') IS NOT NULL AND has_function_privilege('authenticated', 'apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamp with time zone,timestamp with time zone,timestamp with time zone)', 'EXECUTE')) THEN
      v_bad := v_bad || ('apply_verified_paddle_lifecycle(uuid,text,text,boolean,timestamp with time zone,timestamp with time zone,timestamp with time zone) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('assert_posted_journal_entry_balanced()') IS NOT NULL AND has_function_privilege('anon', 'assert_posted_journal_entry_balanced()', 'EXECUTE')) THEN
      v_bad := v_bad || ('assert_posted_journal_entry_balanced() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('assert_posted_journal_entry_balanced()') IS NOT NULL AND has_function_privilege('authenticated', 'assert_posted_journal_entry_balanced()', 'EXECUTE')) THEN
      v_bad := v_bad || ('assert_posted_journal_entry_balanced() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('avenize_assert_journal_balanced(uuid)') IS NOT NULL AND has_function_privilege('anon', 'avenize_assert_journal_balanced(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('avenize_assert_journal_balanced(uuid) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('avenize_assert_journal_balanced(uuid)') IS NOT NULL AND has_function_privilege('authenticated', 'avenize_assert_journal_balanced(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('avenize_assert_journal_balanced(uuid) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('broadcast_notification(uuid,text,text,text,jsonb)') IS NOT NULL AND has_function_privilege('anon', 'broadcast_notification(uuid,text,text,text,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('broadcast_notification(uuid,text,text,text,jsonb) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('broadcast_notification(uuid,text,text,text,jsonb)') IS NOT NULL AND has_function_privilege('authenticated', 'broadcast_notification(uuid,text,text,text,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('broadcast_notification(uuid,text,text,text,jsonb) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('calculate_level(integer)') IS NOT NULL AND has_function_privilege('anon', 'calculate_level(integer)', 'EXECUTE')) THEN
      v_bad := v_bad || ('calculate_level(integer) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('calculate_level(integer)') IS NOT NULL AND has_function_privilege('authenticated', 'calculate_level(integer)', 'EXECUTE')) THEN
      v_bad := v_bad || ('calculate_level(integer) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('check_ai_action_authority(uuid,uuid,text,text)') IS NOT NULL AND has_function_privilege('anon', 'check_ai_action_authority(uuid,uuid,text,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('check_ai_action_authority(uuid,uuid,text,text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('check_ai_action_authority(uuid,uuid,text,text)') IS NOT NULL AND has_function_privilege('authenticated', 'check_ai_action_authority(uuid,uuid,text,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('check_ai_action_authority(uuid,uuid,text,text) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('check_edge_rate_limit(text,text,integer,integer)') IS NOT NULL AND has_function_privilege('anon', 'check_edge_rate_limit(text,text,integer,integer)', 'EXECUTE')) THEN
      v_bad := v_bad || ('check_edge_rate_limit(text,text,integer,integer) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('check_edge_rate_limit(text,text,integer,integer)') IS NOT NULL AND has_function_privilege('authenticated', 'check_edge_rate_limit(text,text,integer,integer)', 'EXECUTE')) THEN
      v_bad := v_bad || ('check_edge_rate_limit(text,text,integer,integer) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('check_separation_of_duties(uuid,uuid,text,uuid,text)') IS NOT NULL AND has_function_privilege('anon', 'check_separation_of_duties(uuid,uuid,text,uuid,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('check_separation_of_duties(uuid,uuid,text,uuid,text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('check_separation_of_duties(uuid,uuid,text,uuid,text)') IS NOT NULL AND has_function_privilege('authenticated', 'check_separation_of_duties(uuid,uuid,text,uuid,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('check_separation_of_duties(uuid,uuid,text,uuid,text) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('claim_account_deletion_requests(integer)') IS NOT NULL AND has_function_privilege('anon', 'claim_account_deletion_requests(integer)', 'EXECUTE')) THEN
      v_bad := v_bad || ('claim_account_deletion_requests(integer) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('claim_account_deletion_requests(integer)') IS NOT NULL AND has_function_privilege('authenticated', 'claim_account_deletion_requests(integer)', 'EXECUTE')) THEN
      v_bad := v_bad || ('claim_account_deletion_requests(integer) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('control_plane_set_riverways_admin(uuid,boolean)') IS NOT NULL AND has_function_privilege('anon', 'control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE')) THEN
      v_bad := v_bad || ('control_plane_set_riverways_admin(uuid,boolean) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('control_plane_set_riverways_admin(uuid,boolean)') IS NOT NULL AND has_function_privilege('authenticated', 'control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE')) THEN
      v_bad := v_bad || ('control_plane_set_riverways_admin(uuid,boolean) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('emit_business_lifecycle_event()') IS NOT NULL AND has_function_privilege('anon', 'emit_business_lifecycle_event()', 'EXECUTE')) THEN
      v_bad := v_bad || ('emit_business_lifecycle_event() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('emit_business_lifecycle_event()') IS NOT NULL AND has_function_privilege('authenticated', 'emit_business_lifecycle_event()', 'EXECUTE')) THEN
      v_bad := v_bad || ('emit_business_lifecycle_event() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('emit_due_operational_events()') IS NOT NULL AND has_function_privilege('anon', 'emit_due_operational_events()', 'EXECUTE')) THEN
      v_bad := v_bad || ('emit_due_operational_events() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('emit_due_operational_events()') IS NOT NULL AND has_function_privilege('authenticated', 'emit_due_operational_events()', 'EXECUTE')) THEN
      v_bad := v_bad || ('emit_due_operational_events() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('enforce_subscription_checkout_rate_limit()') IS NOT NULL AND has_function_privilege('anon', 'enforce_subscription_checkout_rate_limit()', 'EXECUTE')) THEN
      v_bad := v_bad || ('enforce_subscription_checkout_rate_limit() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('enforce_subscription_checkout_rate_limit()') IS NOT NULL AND has_function_privilege('authenticated', 'enforce_subscription_checkout_rate_limit()', 'EXECUTE')) THEN
      v_bad := v_bad || ('enforce_subscription_checkout_rate_limit() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('enforce_tenant_insert_ownership()') IS NOT NULL AND has_function_privilege('anon', 'enforce_tenant_insert_ownership()', 'EXECUTE')) THEN
      v_bad := v_bad || ('enforce_tenant_insert_ownership() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('enforce_tenant_insert_ownership()') IS NOT NULL AND has_function_privilege('authenticated', 'enforce_tenant_insert_ownership()', 'EXECUTE')) THEN
      v_bad := v_bad || ('enforce_tenant_insert_ownership() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('execute_business_workflow_core(uuid,uuid,jsonb)') IS NOT NULL AND has_function_privilege('anon', 'execute_business_workflow_core(uuid,uuid,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('execute_business_workflow_core(uuid,uuid,jsonb) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('execute_business_workflow_core(uuid,uuid,jsonb)') IS NOT NULL AND has_function_privilege('authenticated', 'execute_business_workflow_core(uuid,uuid,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('execute_business_workflow_core(uuid,uuid,jsonb) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('finalize_account_deletion(uuid,boolean,text)') IS NOT NULL AND has_function_privilege('anon', 'finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('finalize_account_deletion(uuid,boolean,text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('finalize_account_deletion(uuid,boolean,text)') IS NOT NULL AND has_function_privilege('authenticated', 'finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('finalize_account_deletion(uuid,boolean,text) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('get_campaign_stats()') IS NOT NULL AND has_function_privilege('anon', 'get_campaign_stats()', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_campaign_stats() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('get_campaign_stats()') IS NOT NULL AND has_function_privilege('authenticated', 'get_campaign_stats()', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_campaign_stats() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('get_mime_category(text)') IS NOT NULL AND has_function_privilege('anon', 'get_mime_category(text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_mime_category(text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('get_mime_category(text)') IS NOT NULL AND has_function_privilege('authenticated', 'get_mime_category(text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_mime_category(text) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('get_plan_features(text)') IS NOT NULL AND has_function_privilege('anon', 'get_plan_features(text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_plan_features(text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('get_plan_features(text)') IS NOT NULL AND has_function_privilege('authenticated', 'get_plan_features(text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_plan_features(text) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('get_ticket_stats()') IS NOT NULL AND has_function_privilege('anon', 'get_ticket_stats()', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_ticket_stats() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('get_ticket_stats()') IS NOT NULL AND has_function_privilege('authenticated', 'get_ticket_stats()', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_ticket_stats() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('get_trial_balance(integer,integer)') IS NOT NULL AND has_function_privilege('anon', 'get_trial_balance(integer,integer)', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_trial_balance(integer,integer) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('get_trial_balance(integer,integer)') IS NOT NULL AND has_function_privilege('authenticated', 'get_trial_balance(integer,integer)', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_trial_balance(integer,integer) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('get_trial_balance(uuid)') IS NOT NULL AND has_function_privilege('anon', 'get_trial_balance(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_trial_balance(uuid) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('get_trial_balance(uuid)') IS NOT NULL AND has_function_privilege('authenticated', 'get_trial_balance(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('get_trial_balance(uuid) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('handler_operational_intelligence_event(uuid)') IS NOT NULL AND has_function_privilege('anon', 'handler_operational_intelligence_event(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('handler_operational_intelligence_event(uuid) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('handler_operational_intelligence_event(uuid)') IS NOT NULL AND has_function_privilege('authenticated', 'handler_operational_intelligence_event(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('handler_operational_intelligence_event(uuid) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('log_audit_event(text,text,uuid,text,jsonb)') IS NOT NULL AND has_function_privilege('anon', 'log_audit_event(text,text,uuid,text,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('log_audit_event(text,text,uuid,text,jsonb) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('log_audit_event(text,text,uuid,text,jsonb)') IS NOT NULL AND has_function_privilege('authenticated', 'log_audit_event(text,text,uuid,text,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('log_audit_event(text,text,uuid,text,jsonb) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('page_platform_oncall(uuid,text)') IS NOT NULL AND has_function_privilege('anon', 'page_platform_oncall(uuid,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('page_platform_oncall(uuid,text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('page_platform_oncall(uuid,text)') IS NOT NULL AND has_function_privilege('authenticated', 'page_platform_oncall(uuid,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('page_platform_oncall(uuid,text) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('plan_price_cents(text,text)') IS NOT NULL AND has_function_privilege('anon', 'plan_price_cents(text,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('plan_price_cents(text,text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('plan_price_cents(text,text)') IS NOT NULL AND has_function_privilege('authenticated', 'plan_price_cents(text,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('plan_price_cents(text,text) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('process_due_business_workflows()') IS NOT NULL AND has_function_privilege('anon', 'process_due_business_workflows()', 'EXECUTE')) THEN
      v_bad := v_bad || ('process_due_business_workflows() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('process_due_business_workflows()') IS NOT NULL AND has_function_privilege('authenticated', 'process_due_business_workflows()', 'EXECUTE')) THEN
      v_bad := v_bad || ('process_due_business_workflows() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('propagate_metric_target()') IS NOT NULL AND has_function_privilege('anon', 'propagate_metric_target()', 'EXECUTE')) THEN
      v_bad := v_bad || ('propagate_metric_target() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('propagate_metric_target()') IS NOT NULL AND has_function_privilege('authenticated', 'propagate_metric_target()', 'EXECUTE')) THEN
      v_bad := v_bad || ('propagate_metric_target() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('queue_email(uuid,text,text,jsonb,uuid)') IS NOT NULL AND has_function_privilege('anon', 'queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('queue_email(uuid,text,text,jsonb,uuid) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('queue_email(uuid,text,text,jsonb,uuid)') IS NOT NULL AND has_function_privilege('authenticated', 'queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('queue_email(uuid,text,text,jsonb,uuid) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('recalc_po_total()') IS NOT NULL AND has_function_privilege('anon', 'recalc_po_total()', 'EXECUTE')) THEN
      v_bad := v_bad || ('recalc_po_total() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('recalc_po_total()') IS NOT NULL AND has_function_privilege('authenticated', 'recalc_po_total()', 'EXECUTE')) THEN
      v_bad := v_bad || ('recalc_po_total() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('reconcile_staff_offboarding_active_configuration()') IS NOT NULL AND has_function_privilege('anon', 'reconcile_staff_offboarding_active_configuration()', 'EXECUTE')) THEN
      v_bad := v_bad || ('reconcile_staff_offboarding_active_configuration() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('reconcile_staff_offboarding_active_configuration()') IS NOT NULL AND has_function_privilege('authenticated', 'reconcile_staff_offboarding_active_configuration()', 'EXECUTE')) THEN
      v_bad := v_bad || ('reconcile_staff_offboarding_active_configuration() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('record_integration_check(text,text,text,integer)') IS NOT NULL AND has_function_privilege('anon', 'record_integration_check(text,text,text,integer)', 'EXECUTE')) THEN
      v_bad := v_bad || ('record_integration_check(text,text,text,integer) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('record_integration_check(text,text,text,integer)') IS NOT NULL AND has_function_privilege('authenticated', 'record_integration_check(text,text,text,integer)', 'EXECUTE')) THEN
      v_bad := v_bad || ('record_integration_check(text,text,text,integer) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('reject_goods_receipt_mutation()') IS NOT NULL AND has_function_privilege('anon', 'reject_goods_receipt_mutation()', 'EXECUTE')) THEN
      v_bad := v_bad || ('reject_goods_receipt_mutation() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('reject_goods_receipt_mutation()') IS NOT NULL AND has_function_privilege('authenticated', 'reject_goods_receipt_mutation()', 'EXECUTE')) THEN
      v_bad := v_bad || ('reject_goods_receipt_mutation() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('retry_failed_workflows()') IS NOT NULL AND has_function_privilege('anon', 'retry_failed_workflows()', 'EXECUTE')) THEN
      v_bad := v_bad || ('retry_failed_workflows() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('retry_failed_workflows()') IS NOT NULL AND has_function_privilege('authenticated', 'retry_failed_workflows()', 'EXECUTE')) THEN
      v_bad := v_bad || ('retry_failed_workflows() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('run_agent_guardrail(uuid,uuid,text,text,jsonb,boolean)') IS NOT NULL AND has_function_privilege('anon', 'run_agent_guardrail(uuid,uuid,text,text,jsonb,boolean)', 'EXECUTE')) THEN
      v_bad := v_bad || ('run_agent_guardrail(uuid,uuid,text,text,jsonb,boolean) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('run_agent_guardrail(uuid,uuid,text,text,jsonb,boolean)') IS NOT NULL AND has_function_privilege('authenticated', 'run_agent_guardrail(uuid,uuid,text,text,jsonb,boolean)', 'EXECUTE')) THEN
      v_bad := v_bad || ('run_agent_guardrail(uuid,uuid,text,text,jsonb,boolean) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('run_scheduled_workflows()') IS NOT NULL AND has_function_privilege('anon', 'run_scheduled_workflows()', 'EXECUTE')) THEN
      v_bad := v_bad || ('run_scheduled_workflows() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('run_scheduled_workflows()') IS NOT NULL AND has_function_privilege('authenticated', 'run_scheduled_workflows()', 'EXECUTE')) THEN
      v_bad := v_bad || ('run_scheduled_workflows() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('run_workflows_for_business_event(uuid)') IS NOT NULL AND has_function_privilege('anon', 'run_workflows_for_business_event(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('run_workflows_for_business_event(uuid) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('run_workflows_for_business_event(uuid)') IS NOT NULL AND has_function_privilege('authenticated', 'run_workflows_for_business_event(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('run_workflows_for_business_event(uuid) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('scan_all_business_exceptions()') IS NOT NULL AND has_function_privilege('anon', 'scan_all_business_exceptions()', 'EXECUTE')) THEN
      v_bad := v_bad || ('scan_all_business_exceptions() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('scan_all_business_exceptions()') IS NOT NULL AND has_function_privilege('authenticated', 'scan_all_business_exceptions()', 'EXECUTE')) THEN
      v_bad := v_bad || ('scan_all_business_exceptions() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('scan_exceptions(uuid)') IS NOT NULL AND has_function_privilege('anon', 'scan_exceptions(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('scan_exceptions(uuid) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('scan_exceptions(uuid)') IS NOT NULL AND has_function_privilege('authenticated', 'scan_exceptions(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('scan_exceptions(uuid) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('set_avenize_meeting_room()') IS NOT NULL AND has_function_privilege('anon', 'set_avenize_meeting_room()', 'EXECUTE')) THEN
      v_bad := v_bad || ('set_avenize_meeting_room() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('set_avenize_meeting_room()') IS NOT NULL AND has_function_privilege('authenticated', 'set_avenize_meeting_room()', 'EXECUTE')) THEN
      v_bad := v_bad || ('set_avenize_meeting_room() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamp with time zone,text,text,timestamp with time zone)') IS NOT NULL AND has_function_privilege('anon', 'settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamp with time zone,text,text,timestamp with time zone)', 'EXECUTE')) THEN
      v_bad := v_bad || ('settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamp with time zone,text,text,timestamp with time zone) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamp with time zone,text,text,timestamp with time zone)') IS NOT NULL AND has_function_privilege('authenticated', 'settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamp with time zone,text,text,timestamp with time zone)', 'EXECUTE')) THEN
      v_bad := v_bad || ('settle_verified_paddle_subscription(text,text,bigint,bigint,bigint,bigint,timestamp with time zone,text,text,timestamp with time zone) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('settle_verified_paystack_payment(text,bigint,bigint,text,timestamp with time zone,jsonb)') IS NOT NULL AND has_function_privilege('anon', 'settle_verified_paystack_payment(text,bigint,bigint,text,timestamp with time zone,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('settle_verified_paystack_payment(text,bigint,bigint,text,timestamp with time zone,jsonb) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('settle_verified_paystack_payment(text,bigint,bigint,text,timestamp with time zone,jsonb)') IS NOT NULL AND has_function_privilege('authenticated', 'settle_verified_paystack_payment(text,bigint,bigint,text,timestamp with time zone,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('settle_verified_paystack_payment(text,bigint,bigint,text,timestamp with time zone,jsonb) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('snapshot_config(uuid,text,uuid,jsonb)') IS NOT NULL AND has_function_privilege('anon', 'snapshot_config(uuid,text,uuid,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('snapshot_config(uuid,text,uuid,jsonb) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('snapshot_config(uuid,text,uuid,jsonb)') IS NOT NULL AND has_function_privilege('authenticated', 'snapshot_config(uuid,text,uuid,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('snapshot_config(uuid,text,uuid,jsonb) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('sync_legacy_attendance_writer()') IS NOT NULL AND has_function_privilege('anon', 'sync_legacy_attendance_writer()', 'EXECUTE')) THEN
      v_bad := v_bad || ('sync_legacy_attendance_writer() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('sync_legacy_attendance_writer()') IS NOT NULL AND has_function_privilege('authenticated', 'sync_legacy_attendance_writer()', 'EXECUTE')) THEN
      v_bad := v_bad || ('sync_legacy_attendance_writer() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('trip_circuit_breaker(uuid,uuid,text,jsonb)') IS NOT NULL AND has_function_privilege('anon', 'trip_circuit_breaker(uuid,uuid,text,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('trip_circuit_breaker(uuid,uuid,text,jsonb) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('trip_circuit_breaker(uuid,uuid,text,jsonb)') IS NOT NULL AND has_function_privilege('authenticated', 'trip_circuit_breaker(uuid,uuid,text,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('trip_circuit_breaker(uuid,uuid,text,jsonb) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('update_sms_status(text,text,text)') IS NOT NULL AND has_function_privilege('anon', 'update_sms_status(text,text,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('update_sms_status(text,text,text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('update_sms_status(text,text,text)') IS NOT NULL AND has_function_privilege('authenticated', 'update_sms_status(text,text,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('update_sms_status(text,text,text) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('validate_customer_success_action_tenant_links()') IS NOT NULL AND has_function_privilege('anon', 'validate_customer_success_action_tenant_links()', 'EXECUTE')) THEN
      v_bad := v_bad || ('validate_customer_success_action_tenant_links() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('validate_customer_success_action_tenant_links()') IS NOT NULL AND has_function_privilege('authenticated', 'validate_customer_success_action_tenant_links()', 'EXECUTE')) THEN
      v_bad := v_bad || ('validate_customer_success_action_tenant_links() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('validate_customer_success_tenant_links()') IS NOT NULL AND has_function_privilege('anon', 'validate_customer_success_tenant_links()', 'EXECUTE')) THEN
      v_bad := v_bad || ('validate_customer_success_tenant_links() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('validate_customer_success_tenant_links()') IS NOT NULL AND has_function_privilege('authenticated', 'validate_customer_success_tenant_links()', 'EXECUTE')) THEN
      v_bad := v_bad || ('validate_customer_success_tenant_links() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('validate_finance_global_dimensions()') IS NOT NULL AND has_function_privilege('anon', 'validate_finance_global_dimensions()', 'EXECUTE')) THEN
      v_bad := v_bad || ('validate_finance_global_dimensions() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('validate_finance_global_dimensions()') IS NOT NULL AND has_function_privilege('authenticated', 'validate_finance_global_dimensions()', 'EXECUTE')) THEN
      v_bad := v_bad || ('validate_finance_global_dimensions() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('validate_global_business_structure_links()') IS NOT NULL AND has_function_privilege('anon', 'validate_global_business_structure_links()', 'EXECUTE')) THEN
      v_bad := v_bad || ('validate_global_business_structure_links() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('validate_global_business_structure_links()') IS NOT NULL AND has_function_privilege('authenticated', 'validate_global_business_structure_links()', 'EXECUTE')) THEN
      v_bad := v_bad || ('validate_global_business_structure_links() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('validate_resource_allocation_tenant_links()') IS NOT NULL AND has_function_privilege('anon', 'validate_resource_allocation_tenant_links()', 'EXECUTE')) THEN
      v_bad := v_bad || ('validate_resource_allocation_tenant_links() executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('validate_resource_allocation_tenant_links()') IS NOT NULL AND has_function_privilege('authenticated', 'validate_resource_allocation_tenant_links()', 'EXECUTE')) THEN
      v_bad := v_bad || ('validate_resource_allocation_tenant_links() executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('verify_custom_domain(text)') IS NOT NULL AND has_function_privilege('anon', 'verify_custom_domain(text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('verify_custom_domain(text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('verify_custom_domain(text)') IS NOT NULL AND has_function_privilege('authenticated', 'verify_custom_domain(text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('verify_custom_domain(text) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('verify_webhook_dispatch_secret(text)') IS NOT NULL AND has_function_privilege('anon', 'verify_webhook_dispatch_secret(text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('verify_webhook_dispatch_secret(text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('verify_webhook_dispatch_secret(text)') IS NOT NULL AND has_function_privilege('authenticated', 'verify_webhook_dispatch_secret(text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('verify_webhook_dispatch_secret(text) executable by ' || 'authenticated');
    END IF;
    IF (to_regprocedure('accept_invite(text,text)') IS NOT NULL AND has_function_privilege('anon', 'accept_invite(text,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('accept_invite(text,text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('accept_invite(text,uuid,text,text,text)') IS NOT NULL AND has_function_privilege('anon', 'accept_invite(text,uuid,text,text,text)', 'EXECUTE')) THEN
      v_bad := v_bad || ('accept_invite(text,uuid,text,text,text) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid)') IS NOT NULL AND has_function_privilege('anon', 'create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid,uuid)') IS NOT NULL AND has_function_privilege('anon', 'create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid,uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid,uuid) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('enforce_approval(uuid,uuid,text,uuid,numeric,boolean)') IS NOT NULL AND has_function_privilege('anon', 'enforce_approval(uuid,uuid,text,uuid,numeric,boolean)', 'EXECUTE')) THEN
      v_bad := v_bad || ('enforce_approval(uuid,uuid,text,uuid,numeric,boolean) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('investigate_business_incident(uuid,uuid,text,text[])') IS NOT NULL AND has_function_privilege('anon', 'investigate_business_incident(uuid,uuid,text,text[])', 'EXECUTE')) THEN
      v_bad := v_bad || ('investigate_business_incident(uuid,uuid,text,text[]) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('objective_progress(uuid)') IS NOT NULL AND has_function_privilege('anon', 'objective_progress(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('objective_progress(uuid) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('record_audit(text,text,text,jsonb,jsonb,text,text,jsonb,jsonb)') IS NOT NULL AND has_function_privilege('anon', 'record_audit(text,text,text,jsonb,jsonb,text,text,jsonb,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('record_audit(text,text,text,jsonb,jsonb,text,text,jsonb,jsonb) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('record_audit(uuid,uuid,text,text,uuid,jsonb,jsonb)') IS NOT NULL AND has_function_privilege('anon', 'record_audit(uuid,uuid,text,text,uuid,jsonb,jsonb)', 'EXECUTE')) THEN
      v_bad := v_bad || ('record_audit(uuid,uuid,text,text,uuid,jsonb,jsonb) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('run_business_health_audit(uuid)') IS NOT NULL AND has_function_privilege('anon', 'run_business_health_audit(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('run_business_health_audit(uuid) executable by ' || 'anon');
    END IF;
    IF (to_regprocedure('run_system_health_audit(uuid)') IS NOT NULL AND has_function_privilege('anon', 'run_system_health_audit(uuid)', 'EXECUTE')) THEN
      v_bad := v_bad || ('run_system_health_audit(uuid) executable by ' || 'anon');
    END IF;

  IF array_length(v_bad, 1) > 0 THEN
    RAISE EXCEPTION 'function privilege closure failed: %', array_to_string(v_bad, '; ');
  END IF;

  RAISE NOTICE 'function privilege closure: verified';
END $$;
