  gathering candidate objects...

# Production reconciliation report

Generated: 2026-10-23T16:16:14Z

Read-only. Candidate and production are compared by catalog inspection;
neither database is modified.

## Object counts

| Object | Candidate | Production |
|---|---|---|
| Functions | 792 | 655 |
| Distinct function names | 750 | 641 |
| Triggers | 307 | 265 |
| Unique indexes | 729 | 719 |

## 1. Functions in production but not in the candidate

Absent objects are not automatically defects — most are superseded or
belong to features outside this release. They are listed so the decision to
leave them is deliberate. The load-bearing ones are identified in section 4.

- `add_xp`
- `bootstrap_default_ai_agents`
- `calculate_invoice_balance`
- `calculate_invoice_tax`
- `cancel_invoice`
- `check_in`
- `check_out`
- `close_business_activity`
- `create_credit_note`
- `create_idempotent_invoice`
- `derive_canonical_graph_links`
- `detect_invoice_vat_exception`
- `emit_canonical_transaction_event`
- `enforce_demand_state_transition`
- `financial_integrity_snapshot`
- `generate_invoice_from_deal`
- `generate_invoice_number`
- `get_appointment_by_reference`
- `get_business_regional_context`
- `get_context_pricing`
- `get_effective_plan`
- `get_public_country_options`
- `get_public_regional_pricing`
- `guard_business_plan_columns`
- `handle_new_user`
- `handle_new_user_defaults`
- `handler_global_business_event`
- `integrity_dependency_exists`
- `issue_credit_note`
- `issue_invoice`
- `mark_expense_reimbursed`
- `open_business_activity`
- `pause_business_activity`
- `platform_admin_access_overview`
- `platform_admin_business_data_breakdown`
- `platform_admin_business_overview`
- `platform_admin_feature_adoption`
- `platform_admin_feature_usage`
- `platform_admin_industry_adoption`
- `platform_admin_lead_source_breakdown`
- `platform_admin_marketing_overview`
- `post_invoice_to_ledger`
- `process_privacy_retention_candidates`
- `queue_portal_invitation_email`
- `reconcile_invoice_vat`
- `reject_expense_claim`
- `reject_leave_request`
- `repair_known_integrity_action`
- `resolve_business_context`
- `resolve_vat_exception`
- `resume_business_activity`
- `run_integrity_dependency_scan`
- `run_integrity_repairs`
- `set_activities_updated_at`
- `set_business_country`
- `set_business_id_from_awarder`
- `set_business_id_from_organizer`
- `set_paystack_transactions_updated_at`
- `set_user_localization`
- `sync_attendance_activity_lifecycle`
- `sync_business_compatibility_fields`
- `sync_leave_request_business_id`
- `sync_meeting_activity_lifecycle`
- `sync_poll_total_votes`
- `sync_staff_compatibility_fields`
- `sync_task_activity_lifecycle`
- `sync_time_entry_activity_lifecycle`
- `track_event`
- `vat_reconciliation_summary`
- `verify_business_os_downstream_effects`
- `verify_business_os_journeys`
- `verify_business_os_transaction_chains`

## 2. Triggers in production but not in the candidate

A missing trigger is a behavioural divergence: production performs work on
write that the candidate will not. Check each table before converging.

- `audit_canonical_goods_receipts ON goods_receipts -> audit_row_change`
- `audit_canonical_lead_requests ON lead_requests -> audit_row_change`
- `audit_canonical_leads ON leads -> audit_row_change`
- `audit_canonical_payroll_records ON payroll_records -> audit_row_change`
- `audit_canonical_projects ON projects -> audit_row_change`
- `audit_canonical_purchase_orders ON purchase_orders -> audit_row_change`
- `audit_canonical_quotes ON quotes -> audit_row_change`
- `audit_canonical_requisitions ON requisitions -> audit_row_change`
- `audit_canonical_resource_allocations ON resource_allocations -> audit_row_change`
- `audit_canonical_sales_orders ON sales_orders -> audit_row_change`
- `audit_canonical_tasks ON tasks -> audit_row_change`
- `businesses_compatibility_fields ON businesses -> sync_business_compatibility_fields`
- `enforce_lead_requests_state ON lead_requests -> enforce_demand_state_transition`
- `enforce_quotes_state ON quotes -> enforce_demand_state_transition`
- `enforce_sales_orders_state ON sales_orders -> enforce_demand_state_transition`
- `events_fill_business_id ON events -> set_business_id_from_organizer`
- `evt_canonical_lead_requests ON lead_requests -> emit_canonical_transaction_event`
- `evt_canonical_leads ON leads -> emit_canonical_transaction_event`
- `evt_canonical_payroll_runs ON payroll_runs -> emit_canonical_transaction_event`
- `evt_canonical_projects ON projects -> emit_canonical_transaction_event`
- `evt_canonical_quotes ON quotes -> emit_canonical_transaction_event`
- `evt_canonical_sales_orders ON sales_orders -> emit_canonical_transaction_event`
- `evt_canonical_staff ON staff -> emit_canonical_transaction_event`
- `evt_canonical_tasks ON tasks -> emit_canonical_transaction_event`
- `evt_staff_joined ON staff -> emit_staff_joined`
- `graph_canonical_goods_receipts ON goods_receipts -> derive_canonical_graph_links`
- `graph_canonical_lead_requests ON lead_requests -> derive_canonical_graph_links`
- `graph_canonical_payroll_records ON payroll_records -> derive_canonical_graph_links`
- `graph_canonical_projects ON projects -> derive_canonical_graph_links`
- `graph_canonical_purchase_orders ON purchase_orders -> derive_canonical_graph_links`
- `graph_canonical_quotes ON quotes -> derive_canonical_graph_links`
- `graph_canonical_resource_allocations ON resource_allocations -> derive_canonical_graph_links`
- `graph_canonical_sales_orders ON sales_orders -> derive_canonical_graph_links`
- `graph_canonical_tasks ON tasks -> derive_canonical_graph_links`
- `leave_requests_business_compatibility ON leave_requests -> sync_leave_request_business_id`
- `merit_entries_fill_business_id ON merit_entries -> set_business_id_from_awarder`
- `on_business_created_defaults ON businesses -> handle_new_business_defaults`
- `poll_votes_sync_total ON poll_votes -> sync_poll_total_votes`
- `post_invoice_to_ledger ON invoices -> post_invoice_to_ledger`
- `purchase_orders_updated_at ON purchase_orders -> update_updated_at`
- `staff_compatibility_fields ON staff -> sync_staff_compatibility_fields`
- `trg_activities_updated_at ON activities -> set_activities_updated_at`
- `trg_attendance_activity_lifecycle ON attendance_records -> sync_attendance_activity_lifecycle`
- `trg_guard_business_plan_columns ON businesses -> guard_business_plan_columns`
- `trg_meeting_activity_lifecycle ON meetings -> sync_meeting_activity_lifecycle`
- `trg_task_activity_lifecycle ON tasks -> sync_task_activity_lifecycle`
- `trg_time_entry_activity_lifecycle ON time_entries -> sync_time_entry_activity_lifecycle`

## 3. Triggers in the candidate but not in production

- `account_deletion_requests_touch ON account_deletion_requests -> touch_account_deletion_requests`
- `announcements_tenant_insert_ownership ON announcements -> enforce_tenant_insert_ownership`
- `approval_requests_update ON approval_requests -> approval_requests_update`
- `audit_logs_created_at ON audit_logs -> update_updated_at`
- `audit_po ON purchase_orders -> audit_procurement_event`
- `audit_vi ON vendor_invoices -> audit_procurement_event`
- `business_email_domains_updated_at ON business_email_domains -> update_updated_at`
- `channels_updated_at ON channels -> update_updated_at`
- `compliance_items_operational_insert_boundary ON compliance_items -> enforce_operational_insert_boundary`
- `data_exports_default_owner ON data_exports -> data_exports_default_owner`
- `departments_tenant_insert_ownership ON departments -> enforce_tenant_insert_ownership`
- `departments_updated_at ON departments -> update_updated_at`
- `email_events_updated_at ON email_events -> update_updated_at`
- `email_templates_updated_at ON email_templates -> update_updated_at`
- `enforce_notification_recipient_tenant_trg ON notifications -> enforce_notification_recipient_tenant`
- `escalation_paths_updated_at ON escalation_paths -> update_updated_at`
- `evt_campaign_converted ON email_campaigns -> emit_campaign_converted`
- `evt_staff_exited ON staff -> emit_staff_event`
- `evt_staff_joined ON staff -> emit_staff_event`
- `feature_flags_updated_at ON feature_flags -> update_updated_at`
- `goods_receipt_lines_immutable ON goods_receipt_lines -> reject_goods_receipt_mutation`
- `goods_receipts_immutable ON goods_receipts -> reject_goods_receipt_mutation`
- `issues_operational_insert_boundary ON issues -> enforce_operational_insert_boundary`
- `kpi_metrics_updated_at ON kpi_metrics -> update_updated_at`
- `leases_updated_at ON lease_agreements -> update_updated_at`
- `leave_requests_updated_at ON leave_requests -> update_updated_at`
- `maintenance_updated_at ON maintenance_requests -> update_updated_at`
- `metric_definitions_updated_at ON metric_definitions -> update_updated_at`
- `notifications_updated_at ON notifications -> update_updated_at`
- `on_business_created ON businesses -> create_default_channel`
- `organogram_nodes_updated_at ON organogram_nodes -> update_updated_at`
- `performance_reviews_updated_at ON performance_reviews -> update_updated_at`
- `po_number_gen ON purchase_orders -> generate_po_number`
- `po_updated_at ON purchase_orders -> update_updated_at`
- `preferences_updated_at ON notification_preferences -> update_updated_at`
- `process_workflows_operational_insert_boundary ON process_workflows -> enforce_operational_insert_boundary`
- `properties_updated_at ON properties -> update_updated_at`
- `reporting_channels_updated_at ON reporting_channels -> update_updated_at`
- `reporting_structure_updated_at ON reporting_structure -> update_updated_at`
- `settings_updated_at ON settings -> update_updated_at`
- `standard_procedures_operational_insert_boundary ON standard_procedures -> enforce_operational_insert_boundary`
- `sync_department_duplicate_columns_trg ON departments -> sync_department_duplicate_columns`
- `teams_tenant_insert_ownership ON teams -> enforce_tenant_insert_ownership`
- `time_entries_updated_at ON time_entries -> update_updated_at`
- `trg_email_events_touch_updated_at ON email_events -> touch_email_events_updated_at`
- `trg_handoff_status_transition ON handoffs -> guard_handoff_status_transition`
- `trg_lead_requests_updated_at ON lead_requests -> update_updated_at`
- `trg_meeting_captures_updated_at ON meeting_captures -> update_updated_at`
- `trg_module_status_updated ON module_status -> update_updated_at`
- `trg_notifications_sync_message ON notifications -> sync_notification_message`
- `trg_notify_comment_mentions ON comments -> notify_comment_mentions`
- `trg_order_notify ON sales_orders -> demand_notify`
- `trg_payment_checkout_rate_limit ON payment_transactions -> enforce_subscription_checkout_rate_limit`
- `trg_quote_notify ON quotes -> demand_notify`
- `trg_request_notify ON lead_requests -> demand_notify`
- `trg_sales_orders_updated_at ON sales_orders -> update_updated_at`
- `trg_sanitize_comment_mentions ON comments -> sanitize_comment_mentions`
- `trg_staff_active_flag_sync ON staff -> sync_staff_active_flag`
- `trg_user_ai_memory_updated ON user_ai_memory -> update_updated_at`
- `trg_user_goals_updated ON user_goals -> update_updated_at`
- `trg_user_pinned_items_updated ON user_pinned_items -> update_updated_at`
- `update_announcements_updated_at ON announcements -> update_updated_at_column`
- `update_approvals_updated_at ON approvals -> update_updated_at_column`
- `update_assets_updated_at ON assets -> update_updated_at_column`
- `update_attendance_records_updated_at ON attendance_records -> update_updated_at_column`
- `update_attendance_summary_updated_at ON attendance_summary -> update_updated_at_column`
- `update_budgets_updated_at ON budgets -> update_updated_at_column`
- `update_currency_balances_updated_at ON currency_balances -> update_updated_at_column`
- `update_departments_updated_at ON departments -> update_updated_at_column`
- `update_documents_updated_at ON documents -> update_updated_at_column`
- `update_email_templates_updated_at ON email_templates -> update_updated_at_column`
- `update_emails_updated_at ON emails -> update_updated_at_column`
- `update_expense_claims_updated_at ON expense_claims -> update_updated_at_column`
- `update_feature_adoption_updated_at ON feature_adoption -> update_updated_at_column`
- `update_leave_balances_updated_at ON leave_balances -> update_updated_at_column`
- `update_leave_requests_updated_at ON leave_requests -> update_updated_at_column`
- `update_maintenance_records_updated_at ON maintenance_records -> update_updated_at_column`
- `update_notifications_updated_at ON notifications -> update_updated_at_column`
- `update_payments_updated_at ON payments -> update_updated_at_column`
- `update_property_on_lease_change ON lease_agreements -> update_property_status`
- `update_rate_limits_updated_at ON rate_limits -> update_updated_at_column`
- `update_resource_bookings_updated_at ON resource_bookings -> update_updated_at_column`
- `update_search_indexes_updated_at ON search_indexes -> update_updated_at_column`
- `update_teams_updated_at ON teams -> update_updated_at_column`
- `update_user_engagement_updated_at ON user_engagement -> update_updated_at_column`
- `update_user_learning_updated_at ON user_learning -> update_updated_at_column`
- `update_whatsapp_updated_at ON whatsapp_messages -> update_updated_at_column`
- `update_workflows_updated_at ON workflows -> update_updated_at_column`
- `vi_updated_at ON vendor_invoices -> update_updated_at`

## 4. Application RPC calls that do not resolve

These are user-visible: the code calls an RPC the database cannot find.

### Called by the app, missing from the CANDIDATE: none

### Called by the app, missing from PRODUCTION

Expected: these are new capabilities in this release. Confirm each is
included in the migration package before deployment.

- `account_deletion_cron_authorized`
- `can_export_business_data`
- `can_export_scoped_data`
- `deactivate_org_unit`
- `get_public_booking_availability`
- `get_public_booking_context`
- `my_security_events`
- `post_goods_receipt`
- `reconcile_email_campaign`
- `record_announcement_view`
- `record_business_capture`
- `save_draft_purchase_order`
- `staff_hr_sensitive`
- `staff_visible_birthdays`

## 5. Unique indexes present on one side only

These matter beyond performance. An `ON CONFLICT` target with no matching
unique index is a statement parse error, so a settlement or idempotent write
aborts on the first attempt and cannot be worked around by retrying.

Compared by shape (table, columns, predicate), not by index name, because
the same index is frequently created under different names on each side.

Restricted to tables that exist on both sides. An index on a table the other
side has not created is expected, and is covered by the table diff instead.

### Present in the candidate, absent from production

- `account_deletion_requests (user_id) WHERE (status = ANY (ARRAY['requested'::text, 'in_review'::text]))`
- `attendance_records (staff_id,date)`
- `business_email_domains (business_id,domain)`
- `business_event_handlers (event_type,handler_fn)`
- `clients (business_id,email)`
- `functional_roles (business_id,name)`
- `kpi_metrics (business_id,metric_key,period_end)`
- `payments (business_id,idempotency_key) WHERE (idempotency_key IS NOT NULL)`
- `payments (business_id,provider,provider_reference) WHERE ((provider = 'paddle'::text) AND (provider_reference IS NOT NULL))`
- `payments (business_id,provider,provider_reference) WHERE ((provider = 'paystack'::text) AND (provider_reference IS NOT NULL))`
- `platform_admins (id)`
- `poll_votes (poll_id,voter_id)`
- `properties (slug)`
- `settings (id)`
- `sso_providers (business_id,provider)`
- `staff_assignments (staff_id,department_id,team_id,is_primary)`
- `subscription_payments (provider,provider_payment_id) WHERE ((provider = 'paddle'::text) AND (provider_payment_id IS NOT NULL))`
- `subscription_payments (provider,provider_payment_id) WHERE ((provider = 'paystack'::text) AND (provider_payment_id IS NOT NULL))`
- `subscription_provider_attempts (idempotency_key)`
- `user_achievements (user_id,achievement_id)`
- `user_activity_daily (user_id,activity_date)`
- `user_goals (user_id,title)`
- `user_mfa (id)`
- `user_pinned_items (user_id,entity_type,entity_id)`

### Present in production, absent from the candidate

- `announcement_views (id)`
- `e_invoices (business_id,idempotency_key) WHERE (idempotency_key IS NOT NULL)`
- `e_invoices (business_id,invoice_id) WHERE (invoice_id IS NOT NULL)`
- `invoices (business_id,idempotency_key) WHERE (idempotency_key IS NOT NULL)`
- `invoices (business_id,invoice_number) WHERE (invoice_number IS NOT NULL)`
- `jobs (job_number)`
- `kpi_metrics (business_id,metric_key,period_end) WHERE (metric_key IS NOT NULL)`
- `onboarding_progress (user_id)`
- `platform_admins (user_id)`
- `self_audit_findings (business_id,audit_dimension,category,title,entity_id)`
- `staff (user_id) WHERE (user_id IS NOT NULL)`
- `staff (user_id,business_id) WHERE ((user_id IS NOT NULL) AND (business_id IS NOT NULL))`
- `subscription_provider_attempts (provider,operation,idempotency_key)`
- `transactional_email_templates (id)`

## 6. What this report does not decide

It reports divergence, not intent. A production-only function may be dead
code, a superseded earlier implementation, or the only working
implementation of a live feature; the catalog cannot distinguish these.
Each entry in sections 1, 2 and 5 needs a deliberate disposition in the
migration package before production convergence is approved.
