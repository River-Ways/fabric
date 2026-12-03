# Production remediation plan — 2026-12-03

Read-only preparation. **Nothing here has been applied.** Every item is tied to a
specific defect, migration, test and rollback, and is blocked on explicit
authorization.

Companion evidence: `PRODUCTION_MIGRATION_EVIDENCE_2026-12-03.md` (coverage),
`ADS_GATE_CSP_PIXEL_BLOCKER_2026-12-03.md` (pixel).

---

## 1. Method and limits

- Presence measured by name against production `pg_catalog` inside a
  `read_only` transaction (`scripts/probe_production_contract_objects.py`).
- Name-level and **lenient**: a function present under any signature counts as
  present, so absence is never over-reported.
- A sample of absent names was re-checked across **all** schemas.
- "Live impact" is judged from the actual call site (error handling included),
  not from the mere presence of a frontend reference.
- The migration tracker was **not** used to classify anything — it is sparse and
  would mislead in both directions (see §3 of the coverage document).

## 2. Classification of all 119 absences

The four categories requested, with counts (computed from the probe output, not
estimated):

| Category | Count | Basis |
| --- | --- | --- |
| **A. Required for current production functionality** | **5 objects** + 1 policy defect | frontend-referenced *and* reached by a live call path |
| **B. Security controls not live** | **71 objects** | `security_sensitive = true`, excluding those counted in A |
| **C. Undeployed feature surface** | **41 objects** | no frontend reference, no security sensitivity |
| **D. Retired / superseded (candidate)** | **2 objects** | see D below |
| **Total** | **119** | |

Security-sensitive objects across the whole inventory: **74** (71 in B + 3 in A).
Frontend-referenced: **6** — the five in A plus `record_business_capture`, which
is referenced by the library but reached by no live UI (see §3, Batch 0).


### A. Required for current production functionality

These are the only absences with a live call path:

| Object | Kind | Migration | Live impact (measured from the call site) |
| --- | --- | --- | --- |
| `comment_attachments` | table | `20261008200000` | `CommentsAndTimeline.tsx:377` inserts; `:289` selects. Attachments cannot be created or listed. |
| `files` | bucket | `20261008200000` | `CommentsAndTimeline.tsx:366` uploads, `:420` signs URLs. Upload fails. |
| `record_announcement_view` | function | `20260914190000` | `Announcements.tsx:156` throws on error and **alerts the user** every time they mark an item read. |
| `staff_visible_birthdays` | function | `zzzzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` | `CompanyHome.tsx:179`, `CompanyWall.tsx:59`. Error ignored → birthdays silently empty. |
| `staff_hr_sensitive` | function | `zzzzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` | `Profile.tsx:86`. Error ignored → date of birth / emergency contact silently empty. |

Plus one defect that is a **policy**, not a missing object:

| Defect | Evidence | Live impact |
| --- | --- | --- |
| `beta_feedback` has RLS enabled and **no INSERT policy** | production `pg_policies` = 1 policy (SELECT only); `authenticated.rolbypassrls = false`; `BetaFeedbackButton.tsx:51` inserts directly, no RPC path | **Every** feedback submission is denied. |

### B. Security controls not live (71 objects)

These are protections the repository claims but production does not enforce.
Grouped by what they protect:

| Protection | Absent objects |
| --- | --- |
| Export authorization | `can_export_business_data`, `can_export_scoped_data`, `export_authority_for_user`, `data_exports_default_owner` |
| Tenant write enforcement | `enforce_tenant_insert_ownership`, `enforce_operational_insert_boundary`, `enforce_notification_recipient_tenant` |
| Membership primitives | `user_in_business`, `is_business_member`, `has_business_role` |
| Collaboration | `can_access_channel`, `can_manage_handoff`, `can_react_to_message`, `guard_handoff_status_transition` |
| Staff directory privacy | `staff_hr_sensitive`, `staff_visible_birthdays` |
| Approvals | `can_act_on_approval`, `current_visible_approval_ids`, `approval_requests_update` |
| Platform / ops | `run_platform_health_check`, `check_api_key_usage`, `expire_recordings`, `riverways_account_deletion_queue` |

**Important nuance, already verified:** these are absent *together with* the
policies and callers that reference them (0 of 18 chat policies reference
`can_access_channel`). So production is not running "deployed code against a
missing function" — it is running the *previous* shape. The consequence is
**missing hardening**, not a live error. That distinction changes the severity
and the urgency: this is not an active breach, it is an unshipped control.

### C. Undeployed feature surface (41 objects)

Tables and views with no frontend reference and no security sensitivity —
features that exist in the chain but were never deployed. Largest clusters:
`039_operations_backbone` (13 tables), `023_company_home_blocks` (5),
`20260824170000_cost_governor` (5), `040_payments_email_whatsapp` (4),
`038_critical_infrastructure` (4), `037_analytics_events_system` (3).

These need a product decision, not a migration decision: deploying them creates
empty tables for features nobody uses. **Recommendation: do not deploy these as
part of defect remediation.** Fold them into the launch plan for whichever
feature actually needs them.

### D. Retired / superseded (candidates)

- **D-1 `reporting_structure`** (table, `023_company_home_blocks.sql`) — recorded
  in the repository's own gap ledger
  (`docs/COMMUNICATION_COLLABORATION_GAP_LEDGER.md`) as *"orphaned / no
  `staff.manager_id`"*. If that assessment still holds, this table should be
  **retired rather than created**.
- **D-2 `sync_department_duplicate_columns`** (function,
  `zzzzzzzzzzzzzzzzzzzzzzzzz_departments_duplicate_column_guard.sql`) — a repair
  helper for duplicated `departments` columns. Its absence is consistent with
  production never having taken those duplicate columns, so the helper has
  nothing to repair. Likely **not needed**.

Both need an owner decision. I have not assumed either; they are listed
separately precisely so they are not swept into a batch by default.


## 3. Remediation batches

Ordered by (defect severity ÷ blast radius). Each batch is independently
reviewable and independently revertible.

### Batch 0 — `record_business_capture` (no action recommended)

| | |
| --- | --- |
| **Status** | Absent in production; **no live UI calls it** |
| **Evidence** | `businessOS.ts:46` and `platform/businessEvents.ts:40` both wrap it; the only textual "caller" in `src/` is a doc comment in `useBusinessPulse.ts`. `emitBusinessEvent` has no real call sites. |
| **Also** | The documented fallback is closed: `emit_business_event` exists but `authenticated` has **no EXECUTE** (service_role only), by design. |
| **Recommendation** | **Do not deploy as part of remediation.** The capture page is a redirect to `/app/meetings`; this is an unused library path. Either wire it to a real UI later, or remove the dead wrapper so the contract stops implying a capability production does not have. |

Recording this as a batch with a "do nothing" outcome is deliberate: it is the
one absence that *looks* like a flagship-feature outage and is not. It was
checked rather than assumed, and the check changed the conclusion.

### Batch 1 — beta feedback submission (P0, narrowest possible)

| | |
| --- | --- |
| **Defect** | `beta_feedback` has no INSERT policy; every submission denied |
| **Migration** | `20261119220000_harden_beta_feedback_analytics_tenant_scope.sql` (already committed, unapplied) |
| **Objects** | 4 policies (2 on `beta_feedback`, 2 on `analytics_events`) + 1 function body (`track_analytics_event`) |
| **Dependencies** | `get_current_staff()` — present in production (verified). No new tables. |
| **Risk** | Low. Policy-only; no schema change; no data movement. |
| **Test** | As `authenticated`: insert feedback for own business → **succeeds**; insert with another business's `business_id` → **denied**; insert with a `staff_id` that is not the caller's → **denied**; owner selects own business → allowed; ordinary staff selects → denied. |
| **Rollback** | Recreate the pre-change policy set (captured in §4). No data to restore. |

Note: this migration's first statements `DROP POLICY IF EXISTS` the *old*
policy names. In production `beta_feedback` already lacks the INSERT policy, so
those drops are no-ops and the file's `CREATE POLICY` is what fixes it. Applying
it is idempotent-safe for the `beta_feedback` half.

### Batch 2 — comment attachments (P0, needs care)

| | |
| --- | --- |
| **Defect** | `comment_attachments` table and `files` storage bucket absent; comment attachments cannot be created or read |
| **Migrations** | `20261008103000_comment_attachments_and_mention_notifications.sql` (table, bucket, 4 storage policies), `20261008200000_shadowed_schema_column_repair.sql` (column repair) |
| **Objects** | 1 table, 1 bucket, 4 storage policies, column additions |
| **Dependencies** | `get_current_staff()` — present. `storage.objects` — present. |
| **Risk** | Medium. Touches `storage.objects` policies, which are shared by every bucket; the policies are bucket-scoped (`bucket_id = 'files'`) and use `DROP POLICY IF EXISTS` first, so they are additive for other buckets. |
| **Test** | Upload to `files` under own business prefix → succeeds; another business's prefix → denied; insert `comment_attachments` row → succeeds; select across tenants → denied; signed URL works for own row only. |
| **Rollback** | Drop the 4 `files_*` policies, drop `comment_attachments`, delete the empty `files` bucket. No business data exists yet, so nothing is lost. |

### Batch 3 — staff directory privacy + announcement views (P1)

| | |
| --- | --- |
| **Defects** | announcement "mark read" alerts on every click; birthdays and HR fields silently empty |
| **Migrations** | `20260914190000_harden_mass_assignment_column_privileges.sql` (`record_announcement_view`), `zzzzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` (`staff_visible_birthdays`, `staff_hr_sensitive`) |
| **Risk** | Medium — this batch *restricts* reads on `staff` columns. If any other live page reads `date_of_birth` directly, it will start returning nothing. **Must be checked before applying**, not after. |
| **Test** | `record_announcement_view` increments exactly once per user per announcement; `staff_visible_birthdays` returns month/day only, never a full date; `staff_hr_sensitive` returns the caller's own row and is denied for a non-owner reading someone else's. |
| **Rollback** | Re-grant the previous column privileges and drop the two functions. Captured in §4. |

### Batch 4 — security closures (P1, review required)

The remaining category-B clusters (export authorization, tenant enforcement,
collaboration, approvals). These are larger and touch RLS across many tables.

**Do not batch these together with 1–3.** They should be reviewed as a set with
the closure migrations that own them, and applied only after the tests in
`tests/database/` for each closure have been re-run against production.

### Batch 5 — CSP pixel origin (P1, needs approval)

| | |
| --- | --- |
| **Defect** | CSP `script-src` omits `connect.facebook.net`; the pixel cannot load |
| **Change** | one origin added to `cloudflare/worker.ts:111` |
| **Test** | with `VITE_META_PIXEL_ID` set, behind `wrangler dev`: grant marketing consent → `window.fbq` defined, no `Refused to load` violation; without consent → no script injected |
| **Rollback** | revert the one-line CSP change and redeploy the Worker |

This is **not** a migration and does not touch production data. It is listed here
only so the whole remediation is in one place. It remains **unapplied** pending
your decision, because the workstream forbids weakening CSP without approval.

## 4. Rollback capture required before applying

Before Batch 1 and Batch 3, capture the exact current definitions so rollback is
a re-run rather than a reconstruction:

```sql
-- policy text for the affected tables
select tablename, policyname, cmd, roles, qual, with_check
  from pg_policies
 where schemaname = 'public'
   and tablename in ('beta_feedback','analytics_events','staff','announcements');

-- column privileges on staff, if Batch 3 proceeds
select grantee, privilege_type, column_name
  from information_schema.column_privileges
 where table_schema = 'public' and table_name = 'staff';
```

This has **not** been run yet — it is part of the pre-apply checklist, and it
writes nothing.

## 5. Pre-apply gate (all four must be satisfied)

1. **Exact contents and dependency review** — each batch above names its
   migrations; the reviewer confirms the dependency chain is satisfied on
   production (all four batches depend only on `get_current_staff()` and
   `storage.objects`, both verified present).
2. **Confirmation of what is actually required** — category C (40 objects) is
   explicitly excluded; category D needs an owner decision.
3. **Backup and rollback** — Supabase takes a daily backup; the policy/privilege
   capture in §4 makes rollback exact. Rollback per batch is stated above.
4. **Narrow scope and explicit approval** — Batch 1 is the smallest change that
   fixes a user-facing defect (policy-only, no schema change). It is the natural
   first authorized step.

## 6. What is not done, and not authorized

- No migration applied, no DDL, no write of any kind to production.
- CSP unchanged.
- No PR merged; PR #863 remains draft and unmerged pending hosted verification.
- Category C is not recommended for deployment as part of this plan.
- Nothing here asserts that applying these batches makes the Ads Gate pass — that
  still requires the real journeys (signup, auth, email, payment, per-role) and
  the Cloudflare Worker version evidence.

---

## Appendix — all 119 absent objects

`fe` = frontend-referenced, `sec` = security-sensitive.

| cat | kind | name | fe | sec | defined_in |
| --- | --- | --- | --- | --- | --- |
| A | function | `record_announcement_view` | Y | Y | `20260914190000_harden_mass_assignment_column_privileges.sql` |
| A | bucket | `files` | Y |  | `20261008200000_shadowed_schema_column_repair.sql` |
| A | table | `comment_attachments` | Y |  | `20261008200000_shadowed_schema_column_repair.sql` |
| A | function | `staff_hr_sensitive` | Y | Y | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |
| A | function | `staff_visible_birthdays` | Y | Y | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |
| B | function | `generate_reporting_update` |  | Y | `023_company_home_blocks.sql` |
| B | function | `get_direct_reports` |  | Y | `023_company_home_blocks.sql` |
| B | function | `get_full_team` |  | Y | `023_company_home_blocks.sql` |
| B | function | `sync_organogram` |  | Y | `023_company_home_blocks.sql` |
| B | function | `trigger_escalation` |  | Y | `023_company_home_blocks.sql` |
| B | function | `update_feature_flag_timestamp` |  | Y | `029_beta_testing_infrastructure.sql` |
| B | function | `update_daily_activity` |  | Y | `037_analytics_events_system.sql` |
| B | function | `update_user_streak` |  | Y | `037_analytics_events_system.sql` |
| B | table | `rate_limits` |  | Y | `038_critical_infrastructure.sql` |
| B | function | `generate_property_slug` |  | Y | `039_operations_backbone.sql` |
| B | function | `update_property_status` |  | Y | `039_operations_backbone.sql` |
| B | function | `user_in_business` |  | Y | `039_operations_backbone.sql` |
| B | function | `increment` |  | Y | `040_payments_email_whatsapp.sql` |
| B | function | `increment_email_clicks` |  | Y | `040_payments_email_whatsapp.sql` |
| B | function | `increment_email_opens` |  | Y | `040_payments_email_whatsapp.sql` |
| B | function | `audit_procurement_event` |  | Y | `045_purchase_vendor_workflow.sql` |
| B | function | `generate_po_number` |  | Y | `045_purchase_vendor_workflow.sql` |
| B | function | `approval_requests_update` |  | Y | `046_missing_table_backfill.sql` |
| B | function | `record_outcome` |  | Y | `060_context_graph_ontology_trust.sql` |
| B | function | `detect_contracts_expiring` |  | Y | `109_event_catalog_completion_and_repairs.sql` |
| B | function | `detect_contracts_expiring_all` |  | Y | `109_event_catalog_completion_and_repairs.sql` |
| B | function | `detect_payroll_due` |  | Y | `109_event_catalog_completion_and_repairs.sql` |
| B | function | `detect_payroll_due_all` |  | Y | `109_event_catalog_completion_and_repairs.sql` |
| B | function | `emit_campaign_converted` |  | Y | `109_event_catalog_completion_and_repairs.sql` |
| B | function | `emit_staff_event` |  | Y | `109_event_catalog_completion_and_repairs.sql` |
| B | function | `usage_cross_business_adoption` |  | Y | `20260101000007_usage_telemetry.sql` |
| B | function | `expire_recordings` |  | Y | `20260818500000_meeting_recording_capture_phase_b.sql` |
| B | function | `list_recordings` |  | Y | `20260818500000_meeting_recording_capture_phase_b.sql` |
| B | function | `cost_governor_compute_ledger` |  | Y | `20260824170000_cost_governor.sql` |
| B | function | `cost_governor_limit_for` |  | Y | `20260824170000_cost_governor.sql` |
| B | function | `cost_governor_resolve_plan` |  | Y | `20260824170000_cost_governor.sql` |
| B | function | `cost_governor_rollup` |  | Y | `20260824170000_cost_governor.sql` |
| B | function | `avenize_post_stock_reconciliation` |  | Y | `20260909235950_thick_core_transaction_integrity.sql` |
| B | function | `enforce_tenant_insert_ownership` |  | Y | `20260914190000_harden_mass_assignment_column_privileges.sql` |
| B | function | `enforce_operational_insert_boundary` |  | Y | `20260914192000_harden_insert_system_fields_v1.sql` |
| B | function | `enforce_subscription_checkout_rate_limit` |  | Y | `20260914195000_harden_payment_checkout_rate_limit.sql` |
| B | function | `cancel_account_deletion` |  | Y | `20260917090000_account_deletion_requests.sql` |
| B | function | `riverways_account_deletion_queue` |  | Y | `20260917090000_account_deletion_requests.sql` |
| B | function | `touch_account_deletion_requests` |  | Y | `20260917090000_account_deletion_requests.sql` |
| B | function | `run_platform_health_check` |  | Y | `20260921100000_pg_cron_platform_health_check.sql` |
| B | function | `notify_comment_mentions` |  | Y | `20261008200000_shadowed_schema_column_repair.sql` |
| B | function | `sanitize_comment_mentions` |  | Y | `20261008200000_shadowed_schema_column_repair.sql` |
| B | function | `set_reporting_manager` |  | Y | `20261008210000_reporting_manager_tenant_guard.sql` |
| B | function | `scan_all_business_exceptions` |  | Y | `20261008213000_observer_exception_scan_schedule.sql` |
| B | function | `consume_sarah_daily_quota` |  | Y | `20261117210000_sarah_atomic_daily_quota.sql` |
| B | function | `check_api_key_usage` |  | Y | `999_security_fixes.sql` |
| B | function | `cleanup_expired_rate_limits` |  | Y | `999_security_fixes.sql` |
| B | function | `get_auth_error_message` |  | Y | `999_security_fixes.sql` |
| B | function | `validate_invite_token` |  | Y | `999_security_fixes.sql` |
| B | function | `has_business_role` |  | Y | `zz_rpc_role_authorization_closure.sql` |
| B | function | `intelligence_cashflow_forecast` |  | Y | `zz_rpc_role_authorization_closure.sql` |
| B | function | `intelligence_early_warnings` |  | Y | `zz_rpc_role_authorization_closure.sql` |
| B | function | `intelligence_sales_performance` |  | Y | `zz_rpc_role_authorization_closure.sql` |
| B | function | `is_business_member` |  | Y | `zz_rpc_role_authorization_closure.sql` |
| B | function | `usage_module_adoption` |  | Y | `zz_rpc_role_authorization_closure.sql` |
| B | function | `create_default_channel` |  | Y | `zzz_auth_protocol_repair.sql` |
| B | function | `demand_notify` |  | Y | `zzzaaa_demand_capture.sql` |
| B | function | `record_business_capture` | Y | Y | `zzzzzz_capture_emitter.sql` |
| B | function | `is_scheduler_context` |  | Y | `zzzzzzzzzzz_scheduler_context_intelligence_jobs.sql` |
| B | function | `sync_staff_active_flag` |  | Y | `zzzzzzzzzzzzzzzz_staff_active_flag_consistency_closure.sql` |
| B | function | `can_manage_handoff` |  | Y | `zzzzzzzzzzzzzzzzz_handoff_authorization_closure.sql` |
| B | function | `guard_handoff_status_transition` |  | Y | `zzzzzzzzzzzzzzzzz_handoff_authorization_closure.sql` |
| B | function | `can_access_channel` |  | Y | `zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql` |
| B | function | `can_react_to_message` |  | Y | `zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql` |
| B | function | `can_export_business_data` |  | Y | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` |
| B | function | `can_export_scoped_data` |  | Y | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` |
| B | function | `data_exports_default_owner` |  | Y | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` |
| B | function | `export_authority_for_user` |  | Y | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` |
| B | function | `can_act_on_approval` |  | Y | `zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql` |
| B | function | `current_visible_approval_ids` |  | Y | `zzzzzzzzzzzzzzzzzzzzzzzz_rls_policy_closure.sql` |
| B | function | `enforce_notification_recipient_tenant` |  | Y | `zzzzzzzzzzzzzzzzzzzzzzzzz_notification_recipient_tenant_guard.sql` |
| C | table | `department_members` |  |  | `023_company_home_blocks.sql` |
| C | table | `escalation_paths` |  |  | `023_company_home_blocks.sql` |
| C | table | `organogram_nodes` |  |  | `023_company_home_blocks.sql` |
| C | table | `reporting_updates` |  |  | `023_company_home_blocks.sql` |
| C | table | `cost_allocations` |  |  | `031_business_infrastructure.sql` |
| C | table | `staff_branch_assignments` |  |  | `031_business_infrastructure.sql` |
| C | table | `staff_documents` |  |  | `032_fix_plan_pricing.sql` |
| C | table | `analytics_summary` |  |  | `037_analytics_events_system.sql` |
| C | table | `feature_adoption` |  |  | `037_analytics_events_system.sql` |
| C | table | `user_engagement` |  |  | `037_analytics_events_system.sql` |
| C | table | `api_usage` |  |  | `038_critical_infrastructure.sql` |
| C | table | `currency_balances` |  |  | `038_critical_infrastructure.sql` |
| C | table | `validation_rules` |  |  | `038_critical_infrastructure.sql` |
| C | table | `approval_templates` |  |  | `039_operations_backbone.sql` |
| C | table | `asset_assignments` |  |  | `039_operations_backbone.sql` |
| C | table | `asset_depreciation` |  |  | `039_operations_backbone.sql` |
| C | table | `attendance_settings` |  |  | `039_operations_backbone.sql` |
| C | table | `attendance_summary` |  |  | `039_operations_backbone.sql` |
| C | table | `booking_conflicts` |  |  | `039_operations_backbone.sql` |
| C | table | `budget_allocations` |  |  | `039_operations_backbone.sql` |
| C | table | `budget_transactions` |  |  | `039_operations_backbone.sql` |
| C | table | `email_variables` |  |  | `039_operations_backbone.sql` |
| C | table | `leave_request_history` |  |  | `039_operations_backbone.sql` |
| C | table | `property_enquiries` |  |  | `039_operations_backbone.sql` |
| C | table | `property_inspections` |  |  | `039_operations_backbone.sql` |
| C | table | `resource_availability` |  |  | `039_operations_backbone.sql` |
| C | table | `email_bounces` |  |  | `040_payments_email_whatsapp.sql` |
| C | table | `email_clicks` |  |  | `040_payments_email_whatsapp.sql` |
| C | table | `whatsapp_optins` |  |  | `040_payments_email_whatsapp.sql` |
| C | table | `whatsapp_templates` |  |  | `040_payments_email_whatsapp.sql` |
| C | table | `vendor_invoices` |  |  | `045_purchase_vendor_workflow.sql` |
| C | view | `unified_maintenance` |  |  | `054_maintenance_unification.sql` |
| C | table | `cost_governor_limits` |  |  | `20260824170000_cost_governor.sql` |
| C | table | `customer_cost_ledger` |  |  | `20260824170000_cost_governor.sql` |
| C | table | `provider_cost_catalog` |  |  | `20260824170000_cost_governor.sql` |
| C | table | `provider_module_map` |  |  | `20260824170000_cost_governor.sql` |
| C | table | `usage_meter_monthly` |  |  | `20260824170000_cost_governor.sql` |
| C | table | `platform_error_ingest_limits` |  |  | `20261014152000_platform_error_ingest_reconciliation.sql` |
| C | table | `sarah_daily_usage` |  |  | `20261117210000_sarah_atomic_daily_quota.sql` |
| C | table | `inventory_categories` |  |  | `998_create_all_missing_tables.sql` |
| C | table | `ticket_comments` |  |  | `998_create_all_missing_tables.sql` |
| D | table | `reporting_structure` |  |  | `023_company_home_blocks.sql` |
| D | function | `sync_department_duplicate_columns` |  |  | `zzzzzzzzzzzzzzzzzzzzzzzzz_departments_duplicate_column_guard.sql` |
