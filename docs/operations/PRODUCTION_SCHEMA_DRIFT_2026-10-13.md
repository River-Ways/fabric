# Production Schema Drift — Evidence and Repair Plan (2026-10-13)

Status: **PRODUCTION GATE RED** (2 failing checks). Every failing object is
committed in the repository migration chain; none is a source defect. The fix is
an approved production migration apply, not a code change.

## Why this document exists

The object-level contract check (`scripts/verify_production_contract.py`)
proves a table **exists**, but a table can exist while a column the frontend
reads does not. `CREATE TABLE IF NOT EXISTS` is a silent no-op when an earlier
migration already created the table with a different shape (the "shadowed
shape" class), so the canonical columns never land. PostgREST then answers
`42703 column ... does not exist` and the page breaks, while the contract check
reports the table as healthy. That blind spot is now closed:
`scripts/verify_production_columns.py` probes the columns the frontend actually
selects and filters on, and it is wired into `scripts/verify-production.sh` as
the `Database columns` check.

## Executed evidence

Command (self-calibrates the live Supabase URL + publishable key from the
deployed bundle; no owner credentials required):

```
APP_URL=https://avenize.com bash scripts/verify-production.sh
```

Result: **43 passed, 2 failed, 0 not-confirmable** — `RESULT: NOT READY`.

Full reports:
- `supabase/contract/verification_report.json` (object-level)
- `supabase/contract/column_drift_report.json` (column-level)

### Failing check 1 — missing table

`comment_attachments` — defined in
`20261008103000_comment_attachments_and_mention_notifications.sql`, referenced by
`src/pages/CommentsAndTimeline.tsx`. Live probe returns `PGRST205` (not in the
schema cache), while its dependencies `comments` and `file_attachments` both
exist (`42501`, i.e. present with RLS).

### Failing check 2 — column drift (22 columns)

`DEPLOYMENT_DRIFT` — the column IS defined in the committed chain; the live
database simply has not had the repair applied:

| table.column | defined in |
| --- | --- |
| activity_timeline.entity_type | 038_critical_infrastructure.sql |
| business_branding.address | 022_business_branding.sql |
| business_branding.email | 022_business_branding.sql |
| business_branding.phone | 022_business_branding.sql |
| business_branding.website | 022_business_branding.sql |
| business_branding.custom_name | 012_custom_branding.sql |
| business_branding.custom_tagline | 012_custom_branding.sql |
| comments.entity_type | 038_critical_infrastructure.sql |
| cost_centers.code | 039_operations_backbone.sql |
| cost_centers.name | 031_business_infrastructure.sql |
| demand_activity.action | 20260903150000_production_contract_reconciliation.sql |
| demand_activity.details | 20260903150000_production_contract_reconciliation.sql |
| demand_activity.entity_id | 20260903150000_production_contract_reconciliation.sql |
| demand_activity.entity_type | 20260903150000_production_contract_reconciliation.sql |
| demand_activity.lead_id | 20260903150000_production_contract_reconciliation.sql |
| meeting_captures.deleted_at | 20260818500000_meeting_recording_capture_phase_b.sql |
| sso_providers.provider | 053_sso_providers.sql |
| sso_providers.label | 053_sso_providers.sql |
| sso_providers.enabled | 053_sso_providers.sql |
| requisition_categories.is_active | 20261008200500_shadowed_column_repair.sql |
| self_audit_findings.due_date | 20261008200500_shadowed_column_repair.sql |
| meeting_captures.deleted_at | 20260818500000_meeting_recording_capture_phase_b.sql |

The `sso_providers` row is the one with a live user-visible consequence:
`get_enabled_sso_providers(p_business_slug)` (deployed and reachable) reads
`sso_providers.provider`/`label`/`enabled`, which do not exist live, so the
public SSO provider lookup returns `[]` for every tenant with a real slug. Live
`probe` of `sso_providers` confirms the legacy 014 catalog shape
(`provider_type`/`name`/`is_enabled`), not the canonical per-business shape.

### Schema defects (5 — separate, more serious class)

These are frontend references to columns **no migration ever creates**. They are
NOT fixed by applying migrations and are tracked here rather than silently
"repaired" (some are deliberate: migration comments state `invoices has no
contact_id` and the intelligence code uses `client_name` instead).

| table.column | note |
| --- | --- |
| approvals.data | no migration defines it |
| crm_pipeline_stages.is_closed | no migration defines it |
| crm_pipeline_stages.is_won | no migration defines it |
| crm_pipeline_stages.stage_key | no migration defines it |
| invoices.contact_id | deliberately absent; 085/086/087 comments confirm |
| market_intelligence_signals.subsidiary_id | no migration defines it |

## Repair plan (owner action)

1. Apply the migration chain to production — the same path used for every prior
   release: `scripts/apply_migrations_live.sh` with `SUPABASE_DB_URL` exported
   (Supabase Dashboard → Project Settings → Database → Connection string). The
   repair migrations (`20261008200500_shadowed_column_repair.sql`,
   `20261008103000_comment_attachments_and_mention_notifications.sql`,
   `20260903150000_production_contract_reconciliation.sql`, …) are idempotent.
2. Re-run `APP_URL=https://avenize.com bash scripts/verify-production.sh` and
   confirm both failing checks clear.
3. Decide the 5 `SCHEMA_DEFECT` references: either add the columns in a
   migration or remove the frontend reference. `invoices.contact_id` should be
   resolved by removing the reference (the canonical attribution is
   `client_name`).

## What this does not change

The `SCHEMA_DEFECT` and `DEPLOYMENT_DRIFT` split is what makes the production
gate actionable: applying migrations clears the drift, and the remaining five
are a small, named code decision — not an unknown.
