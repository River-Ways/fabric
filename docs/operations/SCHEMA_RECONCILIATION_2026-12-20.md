# Schema reconciliation: repository against production

Read-only measurement for Issue #974. No migration was applied, no object was
altered, no ledger row was written.

Tool: `scripts/reconcile_unrecorded_migrations.py` (requires `SUPABASE_DB_URL`).
It resolves DROPs and later-file-wins with the contract generator's own parser,
then compares the declared schema against the live catalog.

## 1. The ledger cannot be used as the accounting device

- ledger rows: **491**
- highest recorded `version`: `20261203110734` (an apply-time timestamp)
- repository migrations: **469**
- repository files whose name is absent from the ledger: **440**

`version` is the time of application, not the migration's identity, and `name`
does not consistently match repository filenames. Comparing versions or names
therefore produces a misleading count in either direction. The earlier figure of
"46 unrecorded migrations" came from a version comparison and must not be used
as a reconciliation denominator.

## 2. Measured result

Declared: 544 tables, 6 views, 645 functions, 10 buckets.

- **119 declared objects do not exist in production.**
- **124 functions exist but their live body differs from the only
  migration that declares them.**
- 109 migrations are affected.

### 2.1 Missing objects

These are declared by the repository and absent from the live catalog. Each names
the file that would create it.

| Migration | Missing object |
|---|---|
| `023_company_home_blocks.sql` | `function generate_reporting_update` |
| `023_company_home_blocks.sql` | `function get_direct_reports` |
| `023_company_home_blocks.sql` | `function get_full_team` |
| `023_company_home_blocks.sql` | `function sync_organogram` |
| `023_company_home_blocks.sql` | `function trigger_escalation` |
| `023_company_home_blocks.sql` | `table department_members` |
| `023_company_home_blocks.sql` | `table escalation_paths` |
| `023_company_home_blocks.sql` | `table organogram_nodes` |
| `023_company_home_blocks.sql` | `table reporting_structure` |
| `023_company_home_blocks.sql` | `table reporting_updates` |
| `029_beta_testing_infrastructure.sql` | `function update_feature_flag_timestamp` |
| `031_business_infrastructure.sql` | `table cost_allocations` |
| `031_business_infrastructure.sql` | `table staff_branch_assignments` |
| `032_fix_plan_pricing.sql` | `table staff_documents` |
| `037_analytics_events_system.sql` | `function update_daily_activity` |
| `037_analytics_events_system.sql` | `function update_user_streak` |
| `037_analytics_events_system.sql` | `table analytics_summary` |
| `037_analytics_events_system.sql` | `table feature_adoption` |
| `037_analytics_events_system.sql` | `table user_engagement` |
| `038_critical_infrastructure.sql` | `table api_usage` |
| `038_critical_infrastructure.sql` | `table currency_balances` |
| `038_critical_infrastructure.sql` | `table rate_limits` |
| `038_critical_infrastructure.sql` | `table validation_rules` |
| `039_operations_backbone.sql` | `function generate_property_slug` |
| `039_operations_backbone.sql` | `function update_property_status` |
| `039_operations_backbone.sql` | `function user_in_business` |
| `039_operations_backbone.sql` | `table approval_templates` |
| `039_operations_backbone.sql` | `table asset_assignments` |
| `039_operations_backbone.sql` | `table asset_depreciation` |
| `039_operations_backbone.sql` | `table attendance_settings` |
| `039_operations_backbone.sql` | `table attendance_summary` |
| `039_operations_backbone.sql` | `table booking_conflicts` |
| `039_operations_backbone.sql` | `table budget_allocations` |
| `039_operations_backbone.sql` | `table budget_transactions` |
| `039_operations_backbone.sql` | `table email_variables` |
| `039_operations_backbone.sql` | `table leave_request_history` |
| `039_operations_backbone.sql` | `table property_enquiries` |
| `039_operations_backbone.sql` | `table property_inspections` |
| `039_operations_backbone.sql` | `table resource_availability` |
| `040_payments_email_whatsapp.sql` | `function increment` |
| `040_payments_email_whatsapp.sql` | `function increment_email_clicks` |
| `040_payments_email_whatsapp.sql` | `function increment_email_opens` |
| `040_payments_email_whatsapp.sql` | `table email_bounces` |
| `040_payments_email_whatsapp.sql` | `table email_clicks` |
| `040_payments_email_whatsapp.sql` | `table whatsapp_optins` |
| `040_payments_email_whatsapp.sql` | `table whatsapp_templates` |
| `045_purchase_vendor_workflow.sql` | `function audit_procurement_event` |
| `045_purchase_vendor_workflow.sql` | `function generate_po_number` |
| `045_purchase_vendor_workflow.sql` | `table vendor_invoices` |
| `046_missing_table_backfill.sql` | `function approval_requests_update` |
| `054_maintenance_unification.sql` | `view unified_maintenance` |
| `060_context_graph_ontology_trust.sql` | `function record_outcome` |
| `109_event_catalog_completion_and_repairs.sql` | `function detect_contracts_expiring` |
| `109_event_catalog_completion_and_repairs.sql` | `function detect_contracts_expiring_all` |
| `109_event_catalog_completion_and_repairs.sql` | `function detect_payroll_due` |
| `109_event_catalog_completion_and_repairs.sql` | `function detect_payroll_due_all` |
| `109_event_catalog_completion_and_repairs.sql` | `function emit_campaign_converted` |
| `109_event_catalog_completion_and_repairs.sql` | `function emit_staff_event` |
| `20260101000007_usage_telemetry.sql` | `function usage_cross_business_adoption` |
| `20260818500000_meeting_recording_capture_phase_b.sql` | `function expire_recordings` |
| `20260818500000_meeting_recording_capture_phase_b.sql` | `function list_recordings` |
| `20260824170000_cost_governor.sql` | `function cost_governor_compute_ledger` |
| `20260824170000_cost_governor.sql` | `function cost_governor_limit_for` |
| `20260824170000_cost_governor.sql` | `function cost_governor_resolve_plan` |
| `20260824170000_cost_governor.sql` | `function cost_governor_rollup` |
| `20260824170000_cost_governor.sql` | `table cost_governor_limits` |
| `20260824170000_cost_governor.sql` | `table customer_cost_ledger` |
| `20260824170000_cost_governor.sql` | `table provider_cost_catalog` |
| `20260824170000_cost_governor.sql` | `table provider_module_map` |
| `20260824170000_cost_governor.sql` | `table usage_meter_monthly` |
| `20260909235950_thick_core_transaction_integrity.sql` | `function avenize_post_stock_reconciliation` |
| `20260914190000_harden_mass_assignment_column_privileges.sql` | `function enforce_tenant_insert_ownership` |
| `20260914190000_harden_mass_assignment_column_privileges.sql` | `function record_announcement_view` |
| `20260914192000_harden_insert_system_fields_v1.sql` | `function enforce_operational_insert_boundary` |
| `20260914195000_harden_payment_checkout_rate_limit.sql` | `function enforce_subscription_checkout_rate_limit` |
| `20260917090000_account_deletion_requests.sql` | `function cancel_account_deletion` |
| `20260917090000_account_deletion_requests.sql` | `function riverways_account_deletion_queue` |
| `20260917090000_account_deletion_requests.sql` | `function touch_account_deletion_requests` |
| `20260921100000_pg_cron_platform_health_check.sql` | `function run_platform_health_check` |
| `20261008200000_shadowed_schema_column_repair.sql` | `bucket files` |
| `20261008200000_shadowed_schema_column_repair.sql` | `function notify_comment_mentions` |
| `20261008200000_shadowed_schema_column_repair.sql` | `function sanitize_comment_mentions` |
| `20261008200000_shadowed_schema_column_repair.sql` | `table comment_attachments` |
| `20261008210000_reporting_manager_tenant_guard.sql` | `function set_reporting_manager` |
| `20261008213000_observer_exception_scan_schedule.sql` | `function scan_all_business_exceptions` |
| `20261014152000_platform_error_ingest_reconciliation.sql` | `table platform_error_ingest_limits` |
| `20261117210000_sarah_atomic_daily_quota.sql` | `function consume_sarah_daily_quota` |
| `20261117210000_sarah_atomic_daily_quota.sql` | `table sarah_daily_usage` |
| `998_create_all_missing_tables.sql` | `table inventory_categories` |
| `998_create_all_missing_tables.sql` | `table ticket_comments` |
| `999_security_fixes.sql` | `function check_api_key_usage` |
| `999_security_fixes.sql` | `function cleanup_expired_rate_limits` |
| `999_security_fixes.sql` | `function get_auth_error_message` |
| `999_security_fixes.sql` | `function validate_invite_token` |
| `zz_rpc_role_authorization_closure.sql` | `function has_business_role` |
| `zz_rpc_role_authorization_closure.sql` | `function intelligence_cashflow_forecast` |
| `zz_rpc_role_authorization_closure.sql` | `function intelligence_early_warnings` |
| `zz_rpc_role_authorization_closure.sql` | `function intelligence_sales_performance` |
| `zz_rpc_role_authorization_closure.sql` | `function is_business_member` |
| `zz_rpc_role_authorization_closure.sql` | `function usage_module_adoption` |
| `zzz_auth_protocol_repair.sql` | `function create_default_channel` |
| `zzzaaa_demand_capture.sql` | `function demand_notify` |
| `zzzzzz_capture_emitter.sql` | `function record_business_capture` |
| `zzzzzzzzzzz_scheduler_context_intelligence_jobs.sql` | `function is_scheduler_context` |
| `zzzzzzzzzzzzzzzz_staff_active_flag_consistency_closure.sql` | `function sync_staff_active_flag` |
| `zzzzzzzzzzzzzzzzz_handoff_authorization_closure.sql` | `function can_manage_handoff` |
| `zzzzzzzzzzzzzzzzz_handoff_authorization_closure.sql` | `function guard_handoff_status_transition` |
| `zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql` | `function can_access_channel` |
| `zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql` | `function can_react_to_message` |
| `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | `function can_export_business_data` |
| `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | `function can_export_scoped_data` |
| `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | `function data_exports_default_owner` |
| `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` | `function export_authority_for_user` |
| `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` | `function staff_hr_sensitive` |
| `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` | `function staff_visible_birthdays` |
| `zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql` | `function can_act_on_approval` |
| `zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql` | `function current_visible_approval_ids` |
| `zzzzzzzzzzzzzzzzzzzzzzzzz_departments_duplicate_column_guard.sql` | `function sync_department_duplicate_columns` |
| `zzzzzzzzzzzzzzzzzzzzzzzzz_notification_recipient_tenant_guard.sql` | `function enforce_notification_recipient_tenant` |

### 2.2 Drifted functions

Each name is declared by exactly one migration, so attribution is unambiguous. A
drift means production was changed outside the repository.

| Migration | Function |
|---|---|
| `005_chat.sql` | `function join_channel` |
| `005_chat.sql` | `function leave_channel` |
| `007_automations.sql` | `function execute_automation_action` |
| `008_support_tickets.sql` | `function log_ticket_activity` |
| `010_accounting.sql` | `function create_journal_entry` |
| `010_accounting.sql` | `function get_account_balance` |
| `011_gamification.sql` | `function award_xp` |
| `011_gamification.sql` | `function unlock_achievement` |
| `011_gamification.sql` | `function update_streak` |
| `014_sso_auth.sql` | `function log_sso_event` |
| `016_customer_portal.sql` | `function accept_portal_invitation` |
| `016_customer_portal.sql` | `function generate_portal_invitation` |
| `016_customer_portal.sql` | `function get_portal_invitation` |
| `016_customer_portal.sql` | `function verify_portal_session` |
| `017_requisitions_approvals.sql` | `function resubmit_requisition` |
| `017_requisitions_approvals.sql` | `function submit_requisition` |
| `018_time_tracking.sql` | `function approve_time_off` |
| `018_time_tracking.sql` | `function deny_time_off` |
| `018_time_tracking.sql` | `function request_time_off` |
| `018_time_tracking.sql` | `function start_time_tracking` |
| `018_time_tracking.sql` | `function stop_time_tracking` |
| `021_monitoring.sql` | `function acknowledge_incident` |
| `036_notifications_system.sql` | `function mark_notification_read` |
| `045_purchase_vendor_workflow.sql` | `function apply_goods_receipt` |
| `045_purchase_vendor_workflow.sql` | `function recalc_po_total` |
| `055_timesheets_approval_cycle.sql` | `function submit_timesheet` |
| `056_trigger_based_audit_logging.sql` | `function audit_row_change` |
| `069_four_reality_persona_intelligence.sql` | `function assess_four_reality_discrepancy` |
| `088_recommendation_outcome_loop.sql` | `function acknowledge_recommendation` |
| `088_recommendation_outcome_loop.sql` | `function mark_recommendation_acted` |
| `088_recommendation_outcome_loop.sql` | `function record_recommendation_outcome` |
| `088_recommendation_outcome_loop.sql` | `function set_recommendation_decision` |
| `092_intelligence_cron_schedules.sql` | `function compute_all_business_health` |
| `092_intelligence_cron_schedules.sql` | `function scan_all_business_data_quality` |
| `108_schema_version_tracking.sql` | `function db_schema_version` |
| `20260101000005_two_flag_module_gate.sql` | `function can_access_module` |
| `20260101000005_two_flag_module_gate.sql` | `function list_accessible_modules` |
| `20260101000010_owner_intelligence.sql` | `function owner_intelligence` |
| `20260101000011_sector_intelligence_behavior_rules.sql` | `function sector_benchmark` |
| `20260101000013_automation_health_and_scheduled.sql` | `function automation_health` |
| `20260818150000_proactive_digest_alerts.sql` | `function compose_business_digest` |
| `20260818150000_proactive_digest_alerts.sql` | `function send_business_digest` |
| `20260818180000_ai_plan_recommendation.sql` | `function recommend_plan` |
| `20260818190000_feature_discovery.sql` | `function feature_discovery` |
| `20260818210000_trial_assistance.sql` | `function trial_assistance` |
| `20260818230000_business_memory_recall.sql` | `function recall_similar_problems` |
| `20260818230000_business_memory_recall.sql` | `function record_diagnosis` |
| `20260818240000_platform_resilience.sql` | `function automation_health_with_dlq` |
| `20260818250000_multi_role_switching.sql` | `function clear_active_role` |
| `20260818270000_business_graph_impact.sql` | `function propagate_impact` |
| `20260818280000_evolved_business_review.sql` | `function compose_business_review` |
| `20260818400000_meeting_lifecycle_phase_a.sql` | `function generate_meeting_token` |
| `20260819090000_discovery_intelligence.sql` | `function discovery_brand_truth_report` |
| `20260819090000_discovery_intelligence.sql` | `function discovery_overview` |
| `20260819090000_discovery_intelligence.sql` | `function discovery_query_leaderboard` |
| `20260819090000_discovery_intelligence.sql` | `function discovery_roi` |
| `20260819090000_discovery_intelligence.sql` | `function record_discovery_referral` |
| `20260821000000_riverways_admin.sql` | `function is_riverways_admin` |
| `20260821160000_riverways_account_management.sql` | `function riverways_admin_list_accounts` |
| `20260821160000_riverways_account_management.sql` | `function riverways_assign_account_type` |
| `20260821170000_payment_entitlement_sync.sql` | `function sync_entitlement_from_subscription` |
| `20260822050000_payments_missing_columns.sql` | `function sync_payment_aliases` |
| `20260822120000_governance_layer.sql` | `function board_governance_overview` |
| `20260822120000_governance_layer.sql` | `function compose_board_report` |
| `20260822150000_payment_provider_ledger.sql` | `function enforce_payment_transaction_transition` |
| `20260824160000_payment_investigation.sql` | `function riverways_payment_investigation` |
| `20260824200000_meeting_lifecycle_compliance.sql` | `function save_meeting_action` |
| `20260824200000_meeting_lifecycle_compliance.sql` | `function save_meeting_decision` |
| `20260825160000_governance_engine.sql` | `function autonomy_feed` |
| `20260825160000_governance_engine.sql` | `function create_incident` |
| `20260825160000_governance_engine.sql` | `function decisions_feed` |
| `20260825160000_governance_engine.sql` | `function governance_overview` |
| `20260825160000_governance_engine.sql` | `function governance_self_health` |
| `20260825160000_governance_engine.sql` | `function incidents_feed` |
| `20260825160000_governance_engine.sql` | `function log_governance_event` |
| `20260825160000_governance_engine.sql` | `function publish_compliance_report` |
| `20260825160000_governance_engine.sql` | `function queue_autonomy_action` |
| `20260825160000_governance_engine.sql` | `function record_autonomy_attempt` |
| `20260825160000_governance_engine.sql` | `function search_audit` |
| `20260825160000_governance_engine.sql` | `function transition_incident` |
| `20260827000000_personal_experience_layer.sql` | `function my_context` |
| `20260909115925_operational_hardening_20260909120000.sql` | `function get_monitoring_summary` |
| `20260909234000_thick_core_workflows.sql` | `function enqueue_avenize_workflow` |
| `20260909234500_thick_core_finance_governance.sql` | `function avenize_assert_journal_balanced` |
| `20260909235950_thick_core_transaction_integrity.sql` | `function avenize_create_audit_event` |
| `20260910002000_thick_core_transactional_posting_v1.sql` | `function avenize_allocate_payment` |
| `20260910002000_thick_core_transactional_posting_v1.sql` | `function avenize_close_fiscal_period` |
| `20260910002000_thick_core_transactional_posting_v1.sql` | `function avenize_reconcile_bank_account` |
| `20260910002000_thick_core_transactional_posting_v1.sql` | `function avenize_release_stock_reservation` |
| `20260910002000_thick_core_transactional_posting_v1.sql` | `function avenize_reserve_stock` |
| `20260910003000_thick_core_invoice_posting_v1.sql` | `function avenize_post_invoice_to_ledger` |
| `20260913030000_sarah_action_approval_layer.sql` | `function approve_sarah_action` |
| `20260913030000_sarah_action_approval_layer.sql` | `function claim_sarah_action` |
| `20260913030000_sarah_action_approval_layer.sql` | `function complete_sarah_action` |
| `20260913030000_sarah_action_approval_layer.sql` | `function create_sarah_action_run` |
| `20260913030000_sarah_action_approval_layer.sql` | `function reject_sarah_action` |
| `20260914174507_security_harden_untrusted_internal_sinks_v1.sql` | `function approve_leave_request` |
| `20260914221000_operational_intelligence_desks.sql` | `function handler_operational_intelligence_event` |
| `20260914221000_operational_intelligence_desks.sql` | `function set_operational_intelligence_cases_updated_at` |
| `20260915100000_operational_intelligence_case_lifecycle.sql` | `function set_operational_intelligence_case_owner` |
| `20260915110000_operational_intelligence_notifications_escalations.sql` | `function run_operational_intelligence_escalations` |
| `20260915110000_operational_intelligence_notifications_escalations.sql` | `function save_operational_intelligence_view` |
| `20260916181000_security_redteam_closure.sql` | `function get_effective_business_entitlement` |
| `20260917090000_account_deletion_requests.sql` | `function request_account_deletion` |
| `20260924210420_metric_target_governance.sql` | `function list_metric_targets` |
| `20260924210420_metric_target_governance.sql` | `function set_metric_target` |
| `20260924230100_full_app_readiness_gate.sql` | `function verify_full_app_readiness` |
| `20260924234000_automatic_process_triggers.sql` | `function execute_business_workflow_core` |
| `20260924234000_automatic_process_triggers.sql` | `function retry_failed_workflows` |
| `20260924234000_automatic_process_triggers.sql` | `function run_workflows_for_business_event` |
| `20260925000001_scheduled_business_workflows.sql` | `function process_due_business_workflows` |
| `20260925002000_business_lifecycle_event_automation.sql` | `function emit_business_lifecycle_event` |
| `20260928203000_webhook_delivery_dispatch.sql` | `function verify_webhook_dispatch_secret` |
| `20260928210000_market_voice_intelligence_closeout.sql` | `function market_voice_overview` |
| `20260928220000_growth_unit_economics.sql` | `function growth_unit_economics` |
| `20260928235000_organization_consolidated_metrics.sql` | `function get_organization_consolidated_metrics` |
| `20260929082800_organization_retention_legal_hold_controls.sql` | `function account_deletion_retention_check` |
| `20260929090050_discovery_observation_write_contract.sql` | `function record_discovery_observation` |
| `20260929093000_account_deletion_processing_queue.sql` | `function claim_account_deletion_requests` |
| `20260929093000_account_deletion_processing_queue.sql` | `function finalize_account_deletion` |
| `20260930160000_ai_capability_memory_and_skills.sql` | `function record_ai_memory` |
| `zzz_auth_protocol_repair.sql` | `function reset_auth_rate_limit` |
| `zzzaaa_demand_capture.sql` | `function demand_funnel` |
| `zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` | `function assert_business_access` |

## 3. Interpretation, and what is NOT established

### Established

1. **The repository is not the source of truth for production functions.** 124 functions
   carry bodies that no migration in this repository produces. A staging environment
   rebuilt from this repository would therefore behave differently from production, and
   the Customer One journey could not be validated against it.

2. **Production is ahead of the repository in places.** Hand-verified example:
   live `join_channel` enforces `auth.uid() IS NOT NULL`, a business-scoped channel
   lookup and `RAISE EXCEPTION` guards; `005_chat.sql` contains none of them. So a
   rebuild from the repository would be **weaker** than production. Reproducibility
   here is a security requirement, not a tidiness preference.

3. **Production also carries authorization helpers the repository declares but has
   never created**: `can_access_channel`, `can_react_to_message`, `can_export_business_data`,
   `can_export_scoped_data`, `can_act_on_approval`, `current_visible_approval_ids`,
   `staff_hr_sensitive`, `staff_visible_birthdays`, `enforce_notification_recipient_tenant`.
   These appear in the missing list. Whether production enforces those rules by some
   other mechanism must be checked before any of them is assumed absent at runtime.

### Not established

- **Drift direction is not proven for all 124.** A marker heuristic (presence of
  `auth.uid()`, `get_current_staff`, `RAISE EXCEPTION`, `business_id`) suggests 26 are
  stricter in production and 2 are looser. Manual inspection of the 2 refuted the
  heuristic in one case: live `create_journal_entry` is **stricter** than the repository
  (it checks `auth.uid()`, the caller's role, and the shape of `p_lines`); the marker
  missed it only because it queries `public.staff` directly instead of calling
  `get_current_staff()`. The heuristic is triage, not a verdict.
- **`request_account_deletion` needs product review, not a code claim.** The live version
  is a simpler self-service insert into `account_deletion_requests` + `privacy_requests`;
  the repository version additionally counts business ownership before proceeding. Whether
  the ownership guard matters is a product decision.
- **Behaviour of the 119 missing objects at runtime** is unmeasured. Their absence from
  the catalog does not prove the corresponding feature is broken if another mechanism
  provides it.

## 4. Why a bulk ledger edit would be wrong

Marking these migrations as applied without applying them would make the ledger claim
effects that the catalog contradicts — it would convert a visible discrepancy into an
invisible one. Replaying the whole chain is equally unsafe: 124 functions already differ,
so replaying would overwrite production behaviour with repository behaviour that is in
places weaker.

The safe sequence is:

1. Build staging from the repository chain.
2. Diff staging against production with this tool.
3. Resolve each difference deliberately: adopt the repository version, adopt the
   production version back into the repository, or reconcile both.
4. Only then record the outcome.

## 5. Reusing this as a gate

    SUPABASE_DB_URL=... python3 scripts/reconcile_unrecorded_migrations.py --md report.md

Exit status is 0 because the tool reports rather than judges; the operator decides.
It is deliberately not wired into CI: CI has no production credential, and a gate that
cannot run is not a gate.
