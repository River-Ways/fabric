# Migration-safety rehearsal - 2026-10-30 (Automation C)

Daily run of the Avenize database and migration-safety rehearsal for
`akinsify00511-cpu/fabric`. Disposable-database rehearsal only - **no
production contact of any kind.**

Candidate: `1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0` (`main`).
Deliverable: `.artifacts/migration-rehearsal.json` (gitignored, so its full
JSON is reproduced verbatim in Appendix A).

**Verdict: NOT CERTIFIED - fail closed, for a concrete reason.** The chain
applies cleanly from empty, but it is **not idempotent**, and a
**tenant-isolation closure does not hold on replay**.

| Rehearsal step | Result |
| --- | --- |
| 1. Provision disposable PostgreSQL 15 | **PASS** (postgres:15, `scratch_db`) |
| 2. Apply shim + full chain | **PASS** - 466/466, baseline empty |
| 3. Idempotency replay | **FAIL** - 92/466, deterministic |
| 3b. Destructive re-apply | **PASS** - object counts stable |
| 4. Missing-object baseline | **PASS** - silent no-op reproduced live |
| 5. Prerequisites / privileges | **PASS** - live |
| 6. Scope match | **PASS** (exit 0) |
| 7. Negative controls | **PASS** - NC-A..NC-D + positive control |
| Static: convergence guards / drift / approve | **PASS** |

## Environment (probed before use)

| Item | Value |
| --- | --- |
| Database image | `postgres:15` (`postgres@sha256:64b99032e218b66b1d1a6334995056e1aa57f50a0c522cc856e72dff0e4b0d63`) |
| Server | PostgreSQL 15.19 (Debian 15.19-1.pgdg13+2) |
| Client | psql (PostgreSQL) 17.11 (Debian 17.11-0+deb13u1) |
| Database | `scratch_db` (disposable; destroyed at end of run) |
| Shim | `tests/database/ci_shim.sql`, sha256 `ad4b2e06...f1a7cec` |
| Chain | 466 `supabase/migrations/*.sql` |

The container was reached over `127.0.0.1:55432` with `PGHOST/PGPORT/PGUSER/
PGPASSWORD/PGDATABASE`; no production credential was read or used.

## Step 2 - shim + full chain

`psql -v ON_ERROR_STOP=1 -f tests/database/ci_shim.sql` applied cleanly
(extensions `pgcrypto`, `ltree`; publication `supabase_realtime`; roles
`anon`/`authenticated`/`service_role`).

`python3 scripts/check_migration_apply.py` -> `Applied 466/466 migrations
cleanly. PASS: every migration applies cleanly.` (exit 0). Baseline
`scripts/migration_apply_baseline.json` is empty, so this is a genuine green,
not a baselined allowance.

## Step 3 - idempotency replay (the blocker)

Each migration was replayed with `psql -v ON_ERROR_STOP=1 -q -f <file>`:

```
REPLAY: total=466 failed=92 clean=374
    87  already exists
     3  cannot change return type
     2  (other: function not unique / closure assertion)
```

The result is deterministic across two replays. Representative verbatim errors:

```
20260818260000_profitability_decomposition.sql:460: ERROR: function name "profitability_leakage" is not unique
20260903150000_production_contract_reconciliation.sql:36: ERROR: cannot change return type of existing function
998_create_all_missing_tables.sql:588: ERROR: cannot change return type of existing function
zz_rpc_role_authorization_closure.sql:1520: ERROR: cannot change return type of existing function
zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql:260: ERROR: tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts p_business_id without a membership guard
```

### 3a. The security closure does not hold on replay (highest severity)

`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` fails at line 260
on replay - its **own post-condition assertion**. The offending RPC is
`public.intelligence_capacity(uuid)`, declared twice:

| File | Language | Guard |
| --- | --- | --- |
| `20260101000006_applied_intelligence.sql:122` | sql | **none** |
| `zz_rpc_role_authorization_closure.sql:1672` | plpgsql | `is_business_member` |

First apply: the higher-sorted guarded plpgsql version wins, so the assertion
passes. Replay: `zz_rpc_role_authorization_closure.sql` aborts early at line
1520 (`cannot change return type of existing function`), file 122 re-runs, and
`CREATE OR REPLACE FUNCTION` switches the language back to `sql` while keeping
`SECURITY DEFINER` and the `authenticated` grant - leaving an **unguarded
SECURITY DEFINER** function over `staff`/`tasks`/`tickets` for a
caller-supplied `p_business_id`.

Verified live after replay:

```
lanname=sql | prosecdef=t | has_guard=f | authenticated_can_exec=t
```

A scan with the closure's own predicate returns exactly one row:
`public.intelligence_capacity(p_business_id uuid)`.

**Closing this requires editing a migration, which this automation is forbidden
to do** - reported as blocker B2 with the full reproduction. It is tracked as
issue #636 (P0) with evidence PR #638.

### 3b. Destructive re-application

A third replay left object counts identical, so no replay destroys objects:

| Object class | Count (after pass 2 and pass 3) |
| --- | --- |
| tables | 549 |
| functions | 776 |
| policies | 1091 |
| triggers | 379 |
| authenticated-executable functions | 664 |

## Step 4 - missing-object baseline (live)

The documented hazard - an existing table re-declared with `CREATE TABLE IF NOT
EXISTS`, which is a silent no-op that never adds the missing columns - was
reproduced live on a scratch database:

```
NOTICE:  relation "widget" already exists, skipping
 expected_cols_present
-----------------------
                     0
```

The real repair was then verified against the rehearsal database:
`comment_attachments` (declared by `20261008103000`, repaired by
`20261008200000_shadowed_schema_column_repair.sql`) has its full canonical
6-column shape after the chain. `scripts/shadowed_table_baseline.json` is
`{"shadowed": {}}`.

## Step 5 - prerequisites and privileges (live)

| Requirement | Present |
| --- | --- |
| extension `pgcrypto` | yes |
| extension `ltree` | yes |
| role `anon` | yes |
| role `authenticated` | yes |
| role `service_role` | yes |
| publication `supabase_realtime` | yes |

## Step 6 - scope match

`python3 scripts/validate_convergence_plan.py --quiet` -> exit 0. The plan's
`reviewed_apply_set` (13 entries) matches `convergence_plan.approved.json`
**exactly**, order and per-migration SHA-256 included. `approve --check` ->
`approval matches the current plan` (exit 0). No drift.

## Step 7 - negative controls

The validator was exercised with injected defects (via `PLAN_FILE` /
`APPROVED_FILE` overrides; no repository file was modified):

| Control | Mutation | Expected | Observed |
| --- | --- | --- | --- |
| NC-A | migration sha256 changed after review | 8 | **8** |
| NC-B | entry dropped from the reviewed set | 5 | **5** |
| NC-C | reviewed set reordered | 5 | **5** |
| NC-D | approved snapshot missing | 6 | **6** |
| PC | unmodified plan (positive control) | 0 | **0** |

A validator that passes everything is not a control; this one fails closed on
every injected defect and passes the unmodified input.

## Static checks (no database)

| Check | Result |
| --- | --- |
| `bash scripts/test_convergence_guards.sh` | **PASS** - 21 passed / 0 failed |
| `bash scripts/schema-drift-check.sh` | **PASS** - 0 unbacked tables, 0 unbacked RPCs |
| `python3 scripts/approve_convergence_plan.py --check` | **PASS** |

The convergence guards are wired into blocking CI: `convergenceGuards.test.ts`
(vitest) locks the fail-closed contract under `npm run test:unit`, and
`scripts/apply_convergence_plan.sh` plus `.github/workflows/schema-drift.yml`
invoke the same validator.

## Blockers

- **B1 (P0)** - the migration chain is not idempotent: 92/466 files fail on
  replay. Issue #636.
- **B2 (P0, security)** - the tenant RPC authorization closure does not hold on
  replay; `intelligence_capacity` is left unguarded. Issue #636 / PR #638.
- **B3 (P1)** - systemic replay hazard: the last definition of 6 tenant
  SECURITY DEFINER RPCs is unguarded. Issue #640, guard PR #641.

## Safety

No production database was contacted. No migration or contract file was edited.
No production credential was read. The disposable container was destroyed at the
end of the run. GitHub Actions runner allocation is out of scope and remains
infrastructure BLOCKED (`runner_id = 0`, zero steps) - never reported as PASS.

## Appendix A - `.artifacts/migration-rehearsal.json` (verbatim)

```json
{
  "automation": "C - database and migration safety rehearsal",
  "run_date_utc": "2026-10-30",
  "candidate_sha": "1fb8f88c7fe75e3e50b7be00b1b111ed6c2954d0",
  "repository": "akinsify00511-cpu/fabric",
  "authority": "disposable-database rehearsal only; no production contact",
  "database": {
    "image": "postgres:15",
    "image_digest": "postgres@sha256:64b99032e218b66b1d1a6334995056e1aa57f50a0c522cc856e72dff0e4b0d63",
    "server_version": "PostgreSQL 15.19 (Debian 15.19-1.pgdg13+2)",
    "client_version": "psql (PostgreSQL) 17.11 (Debian 17.11-0+deb13u1)",
    "database": "scratch_db (disposable)",
    "destroyed_when_done": true
  },
  "inputs": {
    "shim": {
      "path": "tests/database/ci_shim.sql",
      "sha256": "ad4b2e06b1321247ee955d1d7c0bd91fd626c7fc5a0df2622bf5993f3f1a7cec"
    },
    "chain_length": 466,
    "apply_baseline": "scripts/migration_apply_baseline.json (known_failures = [])"
  },
  "steps": {
    "1_provision": {
      "status": "PASS",
      "evidence": "docker run postgres:15; pg_isready accepting connections; select version() = 15.19"
    },
    "2_apply_shim_and_chain": {
      "status": "PASS",
      "exit_code": 0,
      "detail": "Applied 466/466 migrations cleanly",
      "command": "python3 scripts/check_migration_apply.py"
    },
    "3_idempotency_replay": {
      "status": "FAIL",
      "command": "python3 /tmp/replay.py (per-file: psql -v ON_ERROR_STOP=1 -q -f <migration>)",
      "total": 466,
      "clean": 374,
      "failed": 92,
      "deterministic": true,
      "failure_class_summary": {
        "already exists": 87,
        "cannot change return type": 3,
        "other": 2
      },
      "failures": {
        "001_initial_schema.sql": "psql:/workspace/fabric/supabase/migrations/001_initial_schema.sql:15: ERROR:  relation \"businesses\" already exists",
        "002_frontend_compat.sql": "psql:/workspace/fabric/supabase/migrations/002_frontend_compat.sql:92: ERROR:  policy \"Projects same business\" for table \"projects\" already exists",
        "003_social_media.sql": "psql:/workspace/fabric/supabase/migrations/003_social_media.sql:75: ERROR:  policy \"Social posts same business\" for table \"social_posts\" already exists",
        "004_tasks_merit_cashflow.sql": "psql:/workspace/fabric/supabase/migrations/004_tasks_merit_cashflow.sql:62: ERROR:  policy \"Tasks same business\" for table \"tasks\" already exists",
        "005_chat.sql": "psql:/workspace/fabric/supabase/migrations/005_chat.sql:90: ERROR:  policy \"Channels create\" for table \"channels\" already exists",
        "006_knowledge_base.sql": "psql:/workspace/fabric/supabase/migrations/006_knowledge_base.sql:106: ERROR:  policy \"Spaces visible to business\" for table \"kb_spaces\" already exists",
        "007_automations.sql": "psql:/workspace/fabric/supabase/migrations/007_automations.sql:73: ERROR:  policy \"Automations view\" for table \"automations\" already exists",
        "008_support_tickets.sql": "psql:/workspace/fabric/supabase/migrations/008_support_tickets.sql:90: ERROR:  policy \"Tickets visible\" for table \"tickets\" already exists",
        "009_email_campaigns.sql": "psql:/workspace/fabric/supabase/migrations/009_email_campaigns.sql:171: ERROR:  policy \"Contacts view\" for table \"email_contacts\" already exists",
        "010_accounting.sql": "psql:/workspace/fabric/supabase/migrations/010_accounting.sql:13: ERROR:  type \"account_type\" already exists",
        "011_gamification.sql": "psql:/workspace/fabric/supabase/migrations/011_gamification.sql:133: ERROR:  policy \"XP own\" for table \"user_xp\" already exists",
        "012_custom_branding.sql": "psql:/workspace/fabric/supabase/migrations/012_custom_branding.sql:140: ERROR:  policy \"Domains view\" for table \"custom_domains\" already exists",
        "013_notifications_calendar.sql": "psql:/workspace/fabric/supabase/migrations/013_notifications_calendar.sql:171: ERROR:  policy \"Preferences own\" for table \"notification_preferences\" already exists",
        "014_sso_auth.sql": "psql:/workspace/fabric/supabase/migrations/014_sso_auth.sql:128: ERROR:  policy \"SSO Providers view\" for table \"sso_providers\" already exists",
        "015_api_webhooks.sql": "psql:/workspace/fabric/supabase/migrations/015_api_webhooks.sql:171: ERROR:  policy \"Webhooks view\" for table \"webhooks\" already exists",
        "016_customer_portal.sql": "psql:/workspace/fabric/supabase/migrations/016_customer_portal.sql:89: ERROR:  policy \"Invitations manage\" for table \"portal_invitations\" already exists",
        "017_requisitions_approvals.sql": "psql:/workspace/fabric/supabase/migrations/017_requisitions_approvals.sql:181: ERROR:  policy \"Categories view\" for table \"requisition_categories\" already exists",
        "018_time_tracking.sql": "psql:/workspace/fabric/supabase/migrations/018_time_tracking.sql:127: ERROR:  policy \"Time entries view own\" for table \"time_entries\" already exists",
        "019_reports_analytics.sql": "psql:/workspace/fabric/supabase/migrations/019_reports_analytics.sql:262: ERROR:  policy \"Reports view\" for table \"report_definitions\" already exists",
        "020_events.sql": "psql:/workspace/fabric/supabase/migrations/020_events.sql:285: ERROR:  policy \"Event types view\" for table \"event_types\" already exists",
        "021_monitoring.sql": "psql:/workspace/fabric/supabase/migrations/021_monitoring.sql:328: ERROR:  policy \"Monitors view\" for table \"monitors\" already exists",
        "022_business_branding.sql": "psql:/workspace/fabric/supabase/migrations/022_business_branding.sql:272: ERROR:  policy \"Portfolio sections view\" for table \"portfolio_sections\" already exists",
        "023_company_home_blocks.sql": "psql:/workspace/fabric/supabase/migrations/023_company_home_blocks.sql:34: ERROR:  relation \"company_home_blocks\" already exists",
        "025_integrations.sql": "psql:/workspace/fabric/supabase/migrations/025_integrations.sql:92: ERROR:  policy \"Users can view own business social integrations\" for table \"social_integrations\" already exists",
        "026_job_types.sql": "psql:/workspace/fabric/supabase/migrations/026_job_types.sql:52: ERROR:  policy \"Users can view own business job types\" for table \"job_types\" already exists",
        "027_functional_roles.sql": "psql:/workspace/fabric/supabase/migrations/027_functional_roles.sql:54: ERROR:  policy \"Users can view own business functional roles\" for table \"functional_roles\" already exists",
        "028_business_entitlements.sql": "psql:/workspace/fabric/supabase/migrations/028_business_entitlements.sql:157: ERROR:  trigger \"update_business_entitlements_updated_at\" for relation \"business_entitlements\" already exists",
        "029_beta_testing_infrastructure.sql": "psql:/workspace/fabric/supabase/migrations/029_beta_testing_infrastructure.sql:147: ERROR:  policy \"Feature flags readable\" for table \"feature_flags\" already exists",
        "031_business_infrastructure.sql": "psql:/workspace/fabric/supabase/migrations/031_business_infrastructure.sql:512: ERROR:  policy \"Staff can access their business branches\" for table \"branches\" already exists",
        "032_fix_plan_pricing.sql": "psql:/workspace/fabric/supabase/migrations/032_fix_plan_pricing.sql:295: ERROR:  policy \"Staff access leave_types\" for table \"leave_types\" already exists",
        "033_process_workflow_hr.sql": "psql:/workspace/fabric/supabase/migrations/033_process_workflow_hr.sql:227: ERROR:  policy \"Staff access departments\" for table \"departments\" already exists",
        "034_sales_tax_banking.sql": "psql:/workspace/fabric/supabase/migrations/034_sales_tax_banking.sql:320: ERROR:  policy \"Staff access sales_targets\" for table \"sales_targets\" already exists",
        "036_notifications_system.sql": "psql:/workspace/fabric/supabase/migrations/036_notifications_system.sql:15: ERROR:  type \"notification_category\" already exists",
        "037_analytics_events_system.sql": "psql:/workspace/fabric/supabase/migrations/037_analytics_events_system.sql:21: ERROR:  type \"event_category\" already exists",
        "038_critical_infrastructure.sql": "psql:/workspace/fabric/supabase/migrations/038_critical_infrastructure.sql:55: ERROR:  policy \"Admins can view audit logs\" for table \"audit_logs\" already exists",
        "039_operations_backbone.sql": "psql:/workspace/fabric/supabase/migrations/039_operations_backbone.sql:62: ERROR:  relation \"idx_teams_business\" already exists",
        "040_payments_email_whatsapp.sql": "psql:/workspace/fabric/supabase/migrations/040_payments_email_whatsapp.sql:48: ERROR:  relation \"idx_payment_gateways_business\" already exists",
        "041_business_insert_policy.sql": "psql:/workspace/fabric/supabase/migrations/041_business_insert_policy.sql:145: ERROR:  relation \"idx_leads_status\" already exists",
        "042_push_subscriptions.sql": "psql:/workspace/fabric/supabase/migrations/042_push_subscriptions.sql:18: ERROR:  relation \"idx_push_subscriptions_user\" already exists",
        "043_signatures_appointments_schema.sql": "psql:/workspace/fabric/supabase/migrations/043_signatures_appointments_schema.sql:45: ERROR:  policy \"clients_business_select\" for table \"clients\" already exists",
        "044_property_vertical_completion.sql": "psql:/workspace/fabric/supabase/migrations/044_property_vertical_completion.sql:47: ERROR:  policy \"owners_business_all\" for table \"property_owners\" already exists",
        "045_purchase_vendor_workflow.sql": "psql:/workspace/fabric/supabase/migrations/045_purchase_vendor_workflow.sql:61: ERROR:  policy \"vendors_business_all\" for table \"vendors\" already exists",
        "046_missing_table_backfill.sql": "psql:/workspace/fabric/supabase/migrations/046_missing_table_backfill.sql:52: ERROR:  policy \"e_invoices_business_all\" for table \"e_invoices\" already exists",
        "053_sso_providers.sql": "psql:/workspace/fabric/supabase/migrations/053_sso_providers.sql:38: ERROR:  policy \"sso_business_select\" for table \"sso_providers\" already exists",
        "055_timesheets_approval_cycle.sql": "psql:/workspace/fabric/supabase/migrations/055_timesheets_approval_cycle.sql:42: ERROR:  policy \"timesheets_viewable_by_business\" for table \"timesheets\" already exists",
        "057_multi_currency_and_payment_rails.sql": "psql:/workspace/fabric/supabase/migrations/057_multi_currency_and_payment_rails.sql:76: ERROR:  policy \"payment_providers_viewable\" for table \"payment_providers\" already exists",
        "058_business_event_bus.sql": "psql:/workspace/fabric/supabase/migrations/058_business_event_bus.sql:43: ERROR:  policy \"business_events_viewable\" for table \"business_events\" already exists",
        "059_event_emitter_triggers.sql": "psql:/workspace/fabric/supabase/migrations/059_event_emitter_triggers.sql:54: ERROR:  trigger \"evt_payment_received_insert\" for relation \"payments\" already exists",
        "060_context_graph_ontology_trust.sql": "psql:/workspace/fabric/supabase/migrations/060_context_graph_ontology_trust.sql:37: ERROR:  policy \"entity_relationships_viewable\" for table \"entity_relationships\" already exists",
        "061_observer_exceptions_indexes.sql": "psql:/workspace/fabric/supabase/migrations/061_observer_exceptions_indexes.sql:103: ERROR:  policy \"attention_viewable\" for table \"attention_exceptions\" already exists",
        "062_simulation_compensation_affordability.sql": "psql:/workspace/fabric/supabase/migrations/062_simulation_compensation_affordability.sql:48: ERROR:  policy \"simulations_viewable\" for table \"simulations\" already exists",
        "063_intelligence_domains.sql": "psql:/workspace/fabric/supabase/migrations/063_intelligence_domains.sql:221: ERROR:  policy \"objectives_viewable\" for table \"strategic_objectives\" already exists",
        "064_org_memory_authority_multicompany.sql": "psql:/workspace/fabric/supabase/migrations/064_org_memory_authority_multicompany.sql:49: ERROR:  policy \"decisions_viewable\" for table \"decisions\" already exists",
        "065_ai_roles_automation_convenience_veneer_continuity.sql": "psql:/workspace/fabric/supabase/migrations/065_ai_roles_automation_convenience_veneer_continuity.sql:37: ERROR:  policy \"ai_agents_viewable\" for table \"ai_agents\" already exists",
        "066_control_plane_work_routing_action_protocol.sql": "psql:/workspace/fabric/supabase/migrations/066_control_plane_work_routing_action_protocol.sql:37: ERROR:  policy \"control_plane_viewable\" for table \"control_plane_objects\" already exists",
        "067_ai_guardrails_drift_config_impact.sql": "psql:/workspace/fabric/supabase/migrations/067_ai_guardrails_drift_config_impact.sql:31: ERROR:  policy \"aicap_viewable\" for table \"ai_capability_authorities\" already exists",
        "068_self_audit_reconciliation_incidents_flags.sql": "psql:/workspace/fabric/supabase/migrations/068_self_audit_reconciliation_incidents_flags.sql:34: ERROR:  policy \"audit_viewable\" for table \"self_audit_findings\" already exists",
        "069_four_reality_persona_intelligence.sql": "psql:/workspace/fabric/supabase/migrations/069_four_reality_persona_intelligence.sql:36: ERROR:  policy \"four_reality_viewable\" for table \"four_reality_assessments\" already exists",
        "070_enforcement_gate.sql": "psql:/workspace/fabric/supabase/migrations/070_enforcement_gate.sql:34: ERROR:  policy \"enforcement_log_viewable\" for table \"approval_enforcement_logs\" already exists",
        "072_rls_backfill_cross_tenant_tables.sql": "psql:/workspace/fabric/supabase/migrations/072_rls_backfill_cross_tenant_tables.sql:22: ERROR:  policy \"recognition business read\" for table \"recognition\" already exists",
        "074_critical_rls_fix.sql": "psql:/workspace/fabric/supabase/migrations/074_critical_rls_fix.sql:34: ERROR:  policy \"businesses_own_select\" for table \"businesses\" already exists",
        "075_leads_business_id_and_rls.sql": "psql:/workspace/fabric/supabase/migrations/075_leads_business_id_and_rls.sql:39: ERROR:  policy \"leads_public_insert\" for table \"leads\" already exists",
        "078_enable_rls_unprotected_tables.sql": "psql:/workspace/fabric/supabase/migrations/078_enable_rls_unprotected_tables.sql:33: ERROR:  policy \"action_reversals_business\" for table \"action_reversals\" already exists",
        "084_task_management_enhancements.sql": "psql:/workspace/fabric/supabase/migrations/084_task_management_enhancements.sql:49: ERROR:  policy \"task_comments same business read\" for table \"task_comments\" already exists",
        "086_metric_registry_and_engine.sql": "psql:/workspace/fabric/supabase/migrations/086_metric_registry_and_engine.sql:76: ERROR:  policy \"metric_definitions_read\" for table \"metric_definitions\" already exists",
        "094_okr_engine.sql": "psql:/workspace/fabric/supabase/migrations/094_okr_engine.sql:90: ERROR:  trigger \"key_results_updated_at\" for relation \"key_results\" already exists",
        "095_risk_register.sql": "psql:/workspace/fabric/supabase/migrations/095_risk_register.sql:67: ERROR:  trigger \"business_risks_before_insert\" for relation \"business_risks\" already exists",
        "20260101000001_email_templates.sql": "psql:/workspace/fabric/supabase/migrations/20260101000001_email_templates.sql:139: ERROR:  policy \"Business owners can manage email templates\" for table \"email_templates\" already exists",
        "20260101000003_sms_tables.sql": "psql:/workspace/fabric/supabase/migrations/20260101000003_sms_tables.sql:24: ERROR:  relation \"sms_logs\" already exists",
        "20260101000004_gap_fill_modules.sql": "psql:/workspace/fabric/supabase/migrations/20260101000004_gap_fill_modules.sql:267: ERROR:  policy \"staff_access_legal_contracts\" for table \"legal_contracts\" already exists",
        "20260101000005_two_flag_module_gate.sql": "psql:/workspace/fabric/supabase/migrations/20260101000005_two_flag_module_gate.sql:185: ERROR:  policy \"Authenticated read module_plan_tiers\" for table \"module_plan_tiers\" already exists",
        "20260101000007_usage_telemetry.sql": "psql:/workspace/fabric/supabase/migrations/20260101000007_usage_telemetry.sql:33: ERROR:  policy \"usage_events_read_own\" for table \"usage_events\" already exists",
        "20260818150000_proactive_digest_alerts.sql": "psql:/workspace/fabric/supabase/migrations/20260818150000_proactive_digest_alerts.sql:39: ERROR:  policy \"business_digest_log_business_all\" for table \"business_digest_log\" already exists",
        "20260818170000_business_approval_config.sql": "psql:/workspace/fabric/supabase/migrations/20260818170000_business_approval_config.sql:48: ERROR:  policy \"business_approval_config_read\" for table \"business_approval_config\" already exists",
        "20260818200000_pricing_engine.sql": "psql:/workspace/fabric/supabase/migrations/20260818200000_pricing_engine.sql:69: ERROR:  policy \"pricing_tiers_read\" for table \"pricing_tiers\" already exists",
        "20260818260000_profitability_decomposition.sql": "psql:/workspace/fabric/supabase/migrations/20260818260000_profitability_decomposition.sql:460: ERROR:  function name \"profitability_leakage\" is not unique",
        "20260903150000_production_contract_reconciliation.sql": "psql:/workspace/fabric/supabase/migrations/20260903150000_production_contract_reconciliation.sql:36: ERROR:  cannot change return type of existing function",
        "20260909234000_thick_core_workflows.sql": "psql:/workspace/fabric/supabase/migrations/20260909234000_thick_core_workflows.sql:83: ERROR:  policy \"avenize_workflow_steps_select\" for table \"avenize_workflow_steps\" already exists",
        "20260909234500_thick_core_finance_governance.sql": "psql:/workspace/fabric/supabase/migrations/20260909234500_thick_core_finance_governance.sql:51: ERROR:  policy \"avenize_bank_accounts_select\" for table \"avenize_bank_accounts\" already exists",
        "20260909235000_thick_core_migration_and_localization.sql": "psql:/workspace/fabric/supabase/migrations/20260909235000_thick_core_migration_and_localization.sql:36: ERROR:  policy \"avenize_import_jobs_select\" for table \"avenize_import_jobs\" already exists",
        "20260909235500_thick_core_hr_payroll_compliance.sql": "psql:/workspace/fabric/supabase/migrations/20260909235500_thick_core_hr_payroll_compliance.sql:36: ERROR:  policy \"avenize_payroll_runs_select\" for table \"avenize_payroll_runs\" already exists",
        "20260914175438_20260914190000_harden_storage_object_boundaries.sql": "psql:/workspace/fabric/supabase/migrations/20260914175438_20260914190000_harden_storage_object_boundaries.sql:20: ERROR:  policy \"documents_business_read\" for table \"objects\" already exists",
        "20260927051007_conversation_security_and_meeting_chat_reconciliation.sql": "psql:/workspace/fabric/supabase/migrations/20260927051007_conversation_security_and_meeting_chat_reconciliation.sql:62: ERROR:  policy \"meeting_chat_member_select\" for table \"meeting_chat_messages\" already exists",
        "20260927051301_live_chat_management_boundary.sql": "psql:/workspace/fabric/supabase/migrations/20260927051301_live_chat_management_boundary.sql:15: ERROR:  policy \"chat_conversations_update_manager\" for table \"chat_conversations\" already exists",
        "20260927051326_live_chat_message_edit_boundary.sql": "psql:/workspace/fabric/supabase/migrations/20260927051326_live_chat_message_edit_boundary.sql:21: ERROR:  policy \"chat_messages_update_own_or_manager\" for table \"chat_messages\" already exists",
        "20261003150600_native_decision_audit_log.sql": "psql:/workspace/fabric/supabase/migrations/20261003150600_native_decision_audit_log.sql:28: ERROR:  policy \"decision_audit_log_viewable\" for table \"decision_audit_log\" already exists",
        "20261007120000_twenty_structural_crm_primitives.sql": "psql:/workspace/fabric/supabase/migrations/20261007120000_twenty_structural_crm_primitives.sql:58: ERROR:  policy \"Business staff can view object metadata\" for table \"business_objects\" already exists",
        "998_create_all_missing_tables.sql": "psql:/workspace/fabric/supabase/migrations/998_create_all_missing_tables.sql:588: ERROR:  cannot change return type of existing function",
        "zz_rpc_role_authorization_closure.sql": "psql:/workspace/fabric/supabase/migrations/zz_rpc_role_authorization_closure.sql:1520: ERROR:  cannot change return type of existing function",
        "zzzzzzzzzzzzzzzzz_handoff_authorization_closure.sql": "psql:/workspace/fabric/supabase/migrations/zzzzzzzzzzzzzzzzz_handoff_authorization_closure.sql:74: ERROR:  policy \"handoffs_insert\" for table \"handoffs\" already exists",
        "zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql": "psql:/workspace/fabric/supabase/migrations/zzzzzzzzzzzzzzzzzz_channel_messaging_authorization_closure.sql:87: ERROR:  policy \"channels_select\" for table \"channels\" already exists",
        "zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql": "psql:/workspace/fabric/supabase/migrations/zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql:260: ERROR:  tenant rpc closure failed: an authenticated-callable SECURITY DEFINER RPC still accepts p_business_id without a membership guard"
      },
      "failures_sha256": "65980352bbe78c938faa64ed21513585d2d33fa971749549f43a6faff0705bdd"
    },
    "3b_destructive_reapply": {
      "status": "PASS",
      "detail": "object counts identical across passes 2 and 3",
      "counts": {
        "tables": 549,
        "functions": 776,
        "policies": 1091,
        "triggers": 379,
        "auth_exec_funcs": 664
      }
    },
    "4_missing_object_baseline": {
      "status": "PASS",
      "detail": "silent CREATE TABLE IF NOT EXISTS no-op reproduced live (expected_cols_present=0); real repair verified (comment_attachments has 6 canonical columns after chain)"
    },
    "5_prerequisites_privileges": {
      "status": "PASS",
      "detail": "extensions pgcrypto+ltree present; roles anon/authenticated/service_role present; publication supabase_realtime present"
    },
    "6_scope_match": {
      "status": "PASS",
      "exit_code": 0,
      "command": "python3 scripts/validate_convergence_plan.py --quiet",
      "detail": "plan reviewed_apply_set (13) matches approved snapshot exactly (order + per-migration sha256)"
    },
    "7_negative_controls": {
      "status": "PASS",
      "controls": {
        "NC-A mutated migration hash -> exit 8": 8,
        "NC-B dropped plan entry -> exit 5": 5,
        "NC-C reordered plan set -> exit 5": 5,
        "NC-D approved snapshot missing -> exit 6": 6,
        "PC positive control (unmodified) -> exit 0": 0
      }
    },
    "static_checks": {
      "convergence_guards": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "21 passed / 0 failed"
      },
      "schema_drift_check": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "0 unbacked tables, 0 unbacked RPCs; shadowed_table_baseline = {}"
      },
      "approve_check": {
        "status": "PASS",
        "exit_code": 0,
        "detail": "approval matches the current plan"
      }
    }
  },
  "verdict": "NOT CERTIFIED - fail closed",
  "blockers": [
    {
      "id": "B1",
      "severity": "P0",
      "title": "Migration chain is not idempotent on replay",
      "detail": "Replaying the full 466-migration chain against the already-migrated database fails 92/466 files (deterministic). 87 fail with 'already exists' (unguarded DDL), 3 with 'cannot change return type of existing function'. Issue #636.",
      "reproduce": "apply chain once, then re-run python3 scripts/check_migration_apply.py"
    },
    {
      "id": "B2",
      "severity": "P0 (security)",
      "title": "Tenant RPC authorization closure does not hold on replay",
      "detail": "On replay, zz_rpc_role_authorization_closure.sql aborts early at line 1520 ('cannot change return type of existing function'), so 20260101000006_applied_intelligence.sql re-runs and CREATE OR REPLACE switches intelligence_capacity(p_business_id uuid) back to LANGUAGE sql while retaining SECURITY DEFINER and the authenticated grant - leaving an unguarded SECURITY DEFINER RPC over staff/tasks/tickets for a caller-supplied p_business_id. The closure's own post-condition assertion (line 260) then raises. Verified live after replay: lanname=sql, prosecdef=t, has_guard=f, authenticated_can_exec=t. It is the ONLY such RPC after replay.",
      "reproduce": "after replay, run the closure assertion query against public functions; expect intelligence_capacity only"
    },
    {
      "id": "B3",
      "severity": "P1",
      "title": "Six multiply-defined tenant RPCs are last-definition-unguarded (issue #640)",
      "detail": "Systemic replay hazard: the last definition of 6 tenant SECURITY DEFINER RPCs in sort order is unguarded, so any partial replay that re-runs an earlier guarded definition would leave an unguarded form. Follow-up to #636; guard PR #641 open.",
      "reproduce": "see issue #640"
    }
  ],
  "not_certified_reason": "step 3 FAIL (non-idempotent chain) and blocker B2 (tenant isolation lost on replay). Fixing requires editing a migration, which this automation is forbidden to do.",
  "unverified": [
    "production database state (out of scope, forbidden)",
    "GitHub Actions runner execution (runner_id=0, infrastructure BLOCKED, never PASS)"
  ]
}
```
