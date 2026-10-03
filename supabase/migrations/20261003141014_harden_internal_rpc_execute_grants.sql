-- Reconcile production hardening for internal RPC helpers.
-- These functions are trigger/job/internal helpers and are not frontend RPC APIs.
-- Keep them callable by their invoking database/runtime context, but not by API roles.
DO $$
DECLARE
  v_oid oid;
  v_name text;
BEGIN
  FOREACH v_name IN ARRAY ARRAY[
    'advance_action_step','apply_goods_receipt','audit_procurement_event','audit_property_commission','audit_row_change','audit_signature_event',
    'award_xp','cancel_registration','check_achievements','check_in_attendee','cleanup_expired_rate_limits','cleanup_golden_datasets','deny_time_off',
    'detect_contracts_expiring','detect_contracts_expiring_all','detect_customer_inactive_all','detect_payroll_due','detect_payroll_due_all',
    'emit_campaign_converted','emit_deal_lost','emit_deal_won','emit_inventory_low','emit_invoice_overdue','emit_payment_received',
    'emit_project_delayed','emit_staff_event','emit_staff_joined','emit_task_completed','enforce_approval_on_status_change',
    'execute_automation_action','execute_due_automations','handler_derive_relationships','handler_propagate_capture','handler_update_entity_freshness',
    'increment_automation_stats','maintain_task_actual_hours','mark_automation_run_failed','mark_automation_run_success','notify_email_channel'
  ] LOOP
    FOR v_oid IN
      SELECT p.oid
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid=p.pronamespace
      WHERE n.nspname='public' AND p.proname=v_name
    LOOP
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM authenticated', v_oid::regprocedure);
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM anon', v_oid::regprocedure);
      EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM public', v_oid::regprocedure);
    END LOOP;
  END LOOP;
END $$;
