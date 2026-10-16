# CL-12 Step 1 - Production Baseline Evidence (2026-10-16)

Read-only. **No production write occurred.** This is the saved, complete output
of the Step 1 baseline so the figures are independently reproducible rather than
quoted from a prior report.

## Command

```sh
APP_URL=https://app.avenize.com bash scripts/verify-production.sh
```

Self-calibrates the Supabase URL + publishable key from the deployed bundle
(no service-role key required; RLS is the boundary).

## Commits

| Item | Value |
|---|---|
| `main` at capture | `7620e3fa8047af5155ac58186616e050bc415e30` |
| Reviewed plan | `supabase/contract/convergence_plan.json` |
| Approval re-check | `approve_convergence_plan.py --check` -> approval matches |
| Deployed frontend | a calibrated build of `577049a1` (unchanged inputs since) |

## Result

```
Checks passed: 43 | Checks failed: 2 | Not confirmable: 0
RESULT: NOT READY (2 failing checks)

Database/RPC      FAIL  contract broken
Database columns  FAIL  column drift
```

## Object contract (verification_report.json)

| Metric | Count |
|---|---|
| Objects checked | 552 |
| OK | 0 |
| Missing | 0 |
| Signature drift | 0 |
| Unknown | 552 |

### The 8 missing objects -> defining migration

| Object | Class | Defined in |
|---|---|---|
| table `comment_attachments` | AUTO_REPAIR_SAFE | `20261008200000_shadowed_schema_column_repair.sql` |
| function `can_export_business_data` | SECURITY_REPAIR_REQUIRED | `zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` |
| function `demand_funnel` | SECURITY_REPAIR_REQUIRED | `zzzaaa_demand_capture.sql` |
| function `my_security_events` | SECURITY_REPAIR_REQUIRED | `zzzc_my_security_events.sql` |
| function `reconcile_email_campaign` | SECURITY_REPAIR_REQUIRED | `20261010100000_email_events_processing_claim.sql` |
| function `record_announcement_view` | SECURITY_REPAIR_REQUIRED | `20260914190000_harden_mass_assignment_column_privileges.sql` |
| function `record_business_capture` | SECURITY_REPAIR_REQUIRED | `zzzzzz_capture_emitter.sql` |
| function `staff_hr_sensitive` | SECURITY_REPAIR_REQUIRED | `zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql` |

### The 1 signature drift

```
function save_meeting_decision
  manifest: p_meeting_id uuid, p_decision_text text, p_rationale text, p_status text
  live    : p_decision_text, p_meeting_id, p_rationale
```

Resolved by `zzzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql`.

### Edge functions

36 probed: **35 DEPLOYED, 1 MISSING** (`maxkb-knowledge`). CL-14 remains
separate from CL-12; it is reported, not suppressed.

## Column contract (column_drift_report.json)

| Metric | Count |
|---|---|
| Columns probed | 600 |
| Column drift | 0 |
| Schema defects | 0 |

All 0 are `DEPLOYMENT_DRIFT` (a committed migration defines
the column; the live DB lacks it):

| Table.column | Defining migration |
|---|---|
| `activity_timeline.entity_type` | `038_critical_infrastructure.sql` |
| `business_branding.address` | `022_business_branding.sql` |
| `business_branding.custom_name` | `012_custom_branding.sql` |
| `business_branding.custom_tagline` | `012_custom_branding.sql` |
| `business_branding.email` | `022_business_branding.sql` |
| `business_branding.phone` | `022_business_branding.sql` |
| `business_branding.website` | `022_business_branding.sql` |
| `comments.entity_type` | `038_critical_infrastructure.sql` |
| `cost_centers.code` | `039_operations_backbone.sql` |
| `cost_centers.name` | `031_business_infrastructure.sql` |
| `demand_activity.action` | `20260903150000_production_contract_reconciliation.sql` |
| `demand_activity.details` | `20260903150000_production_contract_reconciliation.sql` |
| `demand_activity.entity_id` | `20260903150000_production_contract_reconciliation.sql` |
| `demand_activity.entity_type` | `20260903150000_production_contract_reconciliation.sql` |
| `demand_activity.lead_id` | `20260903150000_production_contract_reconciliation.sql` |
| `meeting_captures.deleted_at` | `20260818500000_meeting_recording_capture_phase_b.sql` |

## Reviewed apply set (13 migrations) - unchanged

Regenerating the plan from these live reports produced a reviewed set
**identical** to the approved one (13/13, same order, byte-identical file), so no
subsequent change invalidated the review.

```
20260824200000_meeting_lifecycle_compliance.sql
20260914190000_harden_mass_assignment_column_privileges.sql
20261008200000_shadowed_schema_column_repair.sql
20261008200500_shadowed_column_repair.sql
20261010100000_email_events_processing_claim.sql
20261016120000_convergence_residual_column_repair.sql
zzzaaa_demand_capture.sql
zzzc_my_security_events.sql
zzzzzz_capture_emitter.sql
zzzzzzz_live_schema_reconcile_docs_comments.sql
zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql
zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy.sql
zzzzzzzzzzzzzzzzzzzzzzzzz_rpc_overload_ambiguity_closure.sql
```

## Status

**CL-12: BLOCKED.** Applied migrations **0**. Requires `SUPABASE_DB_URL` through
an authorized secret-management path plus a confirmed recoverable backup, per
`docs/operations/PRODUCTION_DB_CONVERGENCE_RUNBOOK.md`.
