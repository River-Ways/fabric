-- Internal RPC privilege closure.
-- These functions are implementation/trigger/automation helpers, not public API.
-- They may still be invoked by SECURITY DEFINER routines and database triggers;
-- direct client execution is removed from PUBLIC/anon/authenticated to prevent
-- arbitrary state mutation, event forgery, or control-plane tampering.

DO $$
DECLARE
  r RECORD;
  v_internal_names CONSTANT TEXT[] := ARRAY[
    'advance_action_step',
    'advance_incident',
    'advance_migration',
    'apply_goods_receipt',
    'audit_procurement_event',
    'audit_property_commission',
    'audit_row_change',
    'audit_signature_event',
    'award_xp',
    'award_xp_with_streak',
    'cancel_registration',
    'check_achievements',
    'check_in_attendee',
    'cleanup_expired_rate_limits',
    'cleanup_golden_datasets',
    'decide_timesheet',
    'deny_time_off',
    'detect_contracts_expiring',
    'detect_contracts_expiring_all',
    'detect_customer_inactive_all',
    'detect_payroll_due',
    'detect_payroll_due_all',
    'emit_campaign_converted',
    'emit_deal_lost',
    'emit_deal_won',
    'emit_inventory_low',
    'emit_invoice_overdue',
    'emit_payment_received',
    'emit_project_delayed',
    'emit_staff_event',
    'emit_staff_joined',
    'emit_task_completed',
    'enforce_approval_on_status_change',
    'execute_automation_action',
    'execute_due_automations',
    'handler_derive_relationships',
    'handler_propagate_capture',
    'handler_update_entity_freshness',
    'increment_automation_stats',
    'increment_saved_search_use',
    'increment_user_learning',
    'maintain_task_actual_hours',
    'mark_automation_run_failed',
    'mark_automation_run_success',
    'notify_email_channel'
  ];
BEGIN
  FOR r IN
    SELECT n.nspname AS schema_name,
           p.proname AS function_name,
           pg_get_function_identity_arguments(p.oid) AS identity_args
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = ANY(v_internal_names)
  LOOP
    EXECUTE format(
      'REVOKE EXECUTE ON FUNCTION %I.%I(%s) FROM PUBLIC, anon, authenticated',
      r.schema_name,
      r.function_name,
      r.identity_args
    );
  END LOOP;
END $$;

COMMENT ON SCHEMA public IS 'Avenize internal RPC helpers are deny-by-default; public client API must be explicitly granted.';
