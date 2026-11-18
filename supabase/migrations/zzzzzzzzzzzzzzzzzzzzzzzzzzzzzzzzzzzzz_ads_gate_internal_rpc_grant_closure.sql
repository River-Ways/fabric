-- Final-order reconciliation for internal-only RPC helpers.
-- 998_create_all_missing_tables.sql blanket-grants EXECUTE to authenticated
-- after the dated hardening migration. This closure must run after every
-- function creator and restore the intended API-role boundary.
DO $ads_gate_internal_rpc_grants$
DECLARE
  v_name text;
  v_oid oid;
  v_found boolean;
BEGIN
  FOREACH v_name IN ARRAY ARRAY[
    'advance_action_step',
    'apply_goods_receipt',
    'audit_procurement_event',
    'audit_property_commission',
    'audit_row_change',
    'audit_signature_event',
    'award_xp',
    'cancel_registration',
    'check_achievements',
    'check_in_attendee',
    'cleanup_expired_rate_limits',
    'cleanup_golden_datasets',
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
    'maintain_task_actual_hours',
    'mark_automation_run_failed',
    'mark_automation_run_success',
    'notify_email_channel',
    -- Explicitly revoked cross-business aggregates and the trial trigger helper
    -- must remain non-callable from browser roles after the 998 blanket grant.
    'sector_module_usage',
    'usage_cross_business_adoption',
    'onboarding_conversion',
    'start_trial_on_new_entitlement',
    -- Cross-business statistics and arbitrary-object progress RPCs explicitly
    -- revoked by 20260902094500 must not be re-opened by 998.
    'get_campaign_stats',
    'get_ticket_stats',
    'objective_progress'
  ] LOOP
    v_found := false;
    FOR v_oid IN
      SELECT p.oid
      FROM pg_proc p
      JOIN pg_namespace n ON n.oid = p.pronamespace
      WHERE n.nspname = 'public'
        AND p.proname = v_name
    LOOP
      v_found := true;
      EXECUTE format(
        'REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated',
        v_oid::regprocedure
      );
      EXECUTE format(
        'GRANT EXECUTE ON FUNCTION %s TO service_role',
        v_oid::regprocedure
      );
      IF has_function_privilege('anon', v_oid, 'EXECUTE')
         OR has_function_privilege('authenticated', v_oid, 'EXECUTE')
         OR NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
        RAISE EXCEPTION 'internal RPC grant closure failed for %', v_oid::regprocedure;
      END IF;
    END LOOP;
    IF NOT v_found THEN
      RAISE EXCEPTION 'expected internal RPC helper % is missing from public schema', v_name;
    END IF;
  END LOOP;
END
$ads_gate_internal_rpc_grants$;


-- The dated hardening migration 20260909231000 explicitly removed direct
-- authenticated RPC access from these helpers. They are not frontend-referenced
-- in the RPC manifest. 998 later blanket-grants EXECUTE to authenticated, so
-- preserve that deny-list at the final migration boundary. Missing signatures
-- are skipped to support schema variants. Existing service-role grants are
-- preserved as-is; this closure does not broaden trusted-role privileges.
DO $ads_gate_legacy_internal_rpc_grants$
DECLARE
  v_signature text;
  v_oid oid;
BEGIN
  FOREACH v_signature IN ARRAY ARRAY[
    'public.cashflow_forecast_intelligence(uuid,integer)',
    'public.company_tree(uuid,uuid)',
    'public.compensation_review_recommendation(uuid,uuid)',
    'public.create_idempotent_invoice(uuid,text,text,numeric,numeric,numeric,date,text,text,uuid)',
    'public.data_integrity_scores(uuid)',
    'public.detect_customer_inactive(uuid,integer)',
    'public.financial_health_index(uuid)',
    'public.financial_integrity_snapshot(uuid,date,date)',
    'public.generate_invoice_number(uuid)',
    'public.has_open_recommendation(uuid,text,uuid)',
    'public.impact_analysis_for(uuid,text,uuid)',
    'public.intelligence_capacity(uuid)',
    'public.intelligence_process_bottlenecks(uuid)',
    'public.intelligence_risk_anomalies(uuid)',
    'public.is_feature_enabled(uuid,text)',
    'public.knowledge_concentration(uuid)',
    'public.log_governance_event(text,text,text,text,text,jsonb,uuid,uuid,text)',
    'public.operational_index(uuid)',
    'public.opportunity_intelligence(uuid)',
    'public.people_index(uuid)',
    'public.persona_conflict_detection(uuid,uuid)',
    'public.persona_success_metrics_summary(uuid)',
    'public.recursive_neighbors(uuid,text,uuid,integer)',
    'public.resolve_canonical(uuid,text)',
    'public.salary_affordability(uuid)',
    'public.sales_index(uuid)',
    'public.sales_performance_intelligence(uuid)',
    'public.similar_decisions(uuid,text,text[])',
    'public.strategic_alignment(uuid)',
    'public.trust_index(uuid)',
    'public.control_plane_set_riverways_admin(uuid,boolean)',
    'public.claim_account_deletion_requests(integer)',
    'public.finalize_account_deletion(uuid,boolean,text)',
    'public.reconcile_staff_offboarding_active_configuration()',
    'public.emit_business_lifecycle_event()',
    'public.validate_finance_global_dimensions()',
    'public.verify_webhook_dispatch_secret(text)',
    'public.assert_posted_journal_entry_balanced()',
    'public.derive_canonical_graph_links()',
    'public.emit_canonical_transaction_event()',
    'public.enforce_demand_state_transition()',
    'public.post_invoice_to_ledger()',
    'public.ensure_business_default_accounts(uuid,text)',
    'public.verify_business_os_transaction_chains(uuid)',
    'public.verify_business_os_journeys(uuid)',
    'public.verify_business_os_downstream_effects(uuid)',
    'public.validate_customer_success_tenant_links()',
    'public.validate_customer_success_action_tenant_links()',
    'public.validate_resource_allocation_tenant_links()',
    'public.emit_due_operational_events()',
    'public.sync_legacy_attendance_writer()',
    'public.enforce_subscription_checkout_rate_limit()',
    'public.execute_business_workflow_core(uuid,uuid,jsonb)',
    'public.run_workflows_for_business_event(uuid)',
    'public.run_scheduled_workflows()',
    'public.retry_failed_workflows()',
    'public.enforce_tenant_insert_ownership()',
    'public.set_avenize_meeting_room()',
    'public.update_sms_status(text,text,text)',
    'public.log_audit_event(text,text,uuid,text,jsonb)',
    'public.record_financial_audit(uuid,text,uuid,text,jsonb,jsonb,jsonb)',
    'public.check_edge_rate_limit(text,text,integer,integer)',
    'public.enqueue_meeting_capture_media()',
    'public.fanout_email_event()',
    'public.queue_payment_lifecycle_email()',
    'public.queue_subscription_lifecycle_email()',
    'public.reconcile_email_campaign(uuid)',
    'public.process_due_business_workflows()',
    'public.verify_full_app_readiness()',
    'public.handler_operational_intelligence_event(uuid)',
    'public.supersede_abandoned_attendance_sessions(uuid,uuid)',
    'public.scan_all_business_exceptions()',
    'public.avenize_assert_journal_balanced(uuid)',
    'public.validate_global_business_structure_links()',
    'public.enqueue_meeting_capture_media()',
    'public.fanout_email_event()',
    'public.queue_payment_lifecycle_email()',
    'public.queue_subscription_lifecycle_email()',
    'public.vat_reconciliation_summary(uuid,date,date)'
  ] LOOP
    v_oid := to_regprocedure(v_signature);
    IF v_oid IS NOT NULL THEN
      EXECUTE format(
        'REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated',
        v_oid::regprocedure
      );
      IF has_function_privilege('anon', v_oid, 'EXECUTE')
         OR has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
        RAISE EXCEPTION 'legacy internal RPC browser grant closure failed for %', v_oid::regprocedure;
      END IF;
    END IF;
  END LOOP;
END
$ads_gate_legacy_internal_rpc_grants$;
