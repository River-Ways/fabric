-- Regression: the 998 blanket grant must not expose internal-only helpers.
DO $ads_gate_internal_rpc_grant_test$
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
    'sector_module_usage',
    'usage_cross_business_adoption',
    'onboarding_conversion',
    'start_trial_on_new_entitlement',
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
      IF has_function_privilege('anon', v_oid, 'EXECUTE')
         OR has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
        RAISE EXCEPTION 'API role can execute internal helper %', v_oid::regprocedure;
      END IF;
      IF NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
        RAISE EXCEPTION 'service_role cannot execute internal helper %', v_oid::regprocedure;
      END IF;
    END LOOP;
    IF NOT v_found THEN
      RAISE EXCEPTION 'expected internal helper is missing: %', v_name;
    END IF;
  END LOOP;
END
$ads_gate_internal_rpc_grant_test$;


-- Preserve the explicit internal-RPC deny-list from 20260909231000 across
-- the later 998 blanket grant. Only functions present in this schema variant
-- are asserted; each present signature must be service_role-only.
DO $ads_gate_legacy_internal_rpc_grant_test$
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
    'public.vat_reconciliation_summary(uuid,date,date)'
  ] LOOP
    v_oid := to_regprocedure(v_signature);
    IF v_oid IS NOT NULL THEN
      IF has_function_privilege('anon', v_oid, 'EXECUTE')
         OR has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
        RAISE EXCEPTION 'browser role can execute internal RPC %', v_oid::regprocedure;
      END IF;
      IF NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
        RAISE EXCEPTION 'service_role cannot execute internal RPC %', v_oid::regprocedure;
      END IF;
    END IF;
  END LOOP;
END
$ads_gate_legacy_internal_rpc_grant_test$;
