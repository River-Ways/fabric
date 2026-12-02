# LIVE CONTRACT VERIFICATION — 2026-12-02

**Mode:** read-only (`set_session(readonly=True)`). No DDL, no DML, no migration,
no repair. Every statement below is a `SELECT` against `information_schema`,
`pg_proc`, `pg_policies`, `pg_trigger`, `to_regclass` or `storage.buckets`.
**Baseline:** `main` @ `ee85366`.
**Predecessor:** `LIVE_DATABASE_STATE_2026-12-02.md` (object existence, 1,086/1,205).

The question this answers is not "does the manifest name exist live" but "does the
live database satisfy the contracts the application actually depends on".

---

## 1. The application's contract, probed column by column

Extracted every column the frontend reads — `.from(t).select('a,b')` lists and
`.eq/.neq/.gt/.lt/…` filter keys — using the repository's own extractor
(`scripts/verify_production_columns.py`), then checked each against
`information_schema.columns` live.

| Measure | Value |
|---|---|
| Frontend column references | **861** |
| Distinct tables referenced | **246** |
| Tables that do not exist live | **1** |
| Columns missing from an existing live table | **13** |

That is a very different picture from the 119 object-level gaps. **From the
application's perspective, 14 things are broken, not 119.**

### The 14, classified

| Object | Defined in repo chain? | Classification |
|---|---|---|
| `comment_attachments` (table) | yes — `20261008200000` | **DEPLOYMENT_DRIFT** |
| `activity_timeline.entity_type` | yes — `038_critical_infrastructure` | **DEPLOYMENT_DRIFT** |
| `business_branding.custom_name` | yes — `012_custom_branding` | **DEPLOYMENT_DRIFT** |
| `business_branding.custom_tagline` | yes — `012_custom_branding` | **DEPLOYMENT_DRIFT** |
| `comments.entity_type` | yes — `038_critical_infrastructure` | **DEPLOYMENT_DRIFT** |
| `cost_centers.name` | yes — `031_business_infrastructure` | **DEPLOYMENT_DRIFT** |
| `demand_activity.action` | yes — `20260903150000` | **DEPLOYMENT_DRIFT** |
| `demand_activity.details` | yes — `20260903150000` | **DEPLOYMENT_DRIFT** |
| `demand_activity.entity_id` | yes — `20260903150000` | **DEPLOYMENT_DRIFT** |
| `demand_activity.entity_type` | yes — `20260903150000` | **DEPLOYMENT_DRIFT** |
| `demand_activity.lead_id` | yes — `20260903150000` | **DEPLOYMENT_DRIFT** |
| `meeting_captures.deleted_at` | yes — `20260818500000` | **DEPLOYMENT_DRIFT** |
| `staff_benefits.staff_id` | yes — `032_fix_plan_pricing` | **DEPLOYMENT_DRIFT** |
| `staff_contracts.business_id` | **no migration defines it** | **SCHEMA_DEFECT** |

**13 deployment drift, 1 code defect.** `staff_contracts.business_id` is the one
that is the repository's fault: the frontend selects a column that no migration
ever creates, so that query fails with `42703` on every environment, live or
fresh. Every other item is a migration that exists and has not been applied.

### What this probe does not cover

Simple selects and filter keys only. Embedded selects
(`staff:staff_id(name,email)`), `select('*')`, and columns reached through RPC
bodies are not in the 861. The true count of column-level incompatibilities is
therefore **higher** than 13; this is a floor, and it is the floor that matters
because these are the references that break a page outright.

---

## 2. The 29 missing objects from 2026-dated migrations

Object existence was re-checked, then each absence was investigated for a live
implementation under another name. Name similarity alone is not evidence, so each
row records what was actually established.

| Cluster | Missing | Live equivalent found | Classification |
|---|---|---|---|
| **Cost governor** (`20260824170000`) | 5 tables (`cost_governor_limits`, `customer_cost_ledger`, `provider_cost_catalog`, `provider_module_map`, `usage_meter_monthly`), 4 functions (`cost_governor_compute_ledger`, `cost_governor_limit_for`, `cost_governor_resolve_plan`, `cost_governor_rollup`) | **`cost_governor()` exists live with two overloads** (`()`, `(uuid)`) | **PARTIAL_OR_INCOMPATIBLE** — the capability exists as a single function, the table-and-helper contract does not |
| **Sarah daily quota** (`20261117210000`) | `sarah_daily_usage` (table), `consume_sarah_daily_quota` (function) | none. `sarah_action_runs` is unrelated (run log, not quota) | **ABSENT** |
| **Account deletion** (`20260917090000`) | `cancel_account_deletion`, `riverways_account_deletion_queue`, `touch_account_deletion_requests` | `request_account_deletion`, `finalize_account_deletion`, `account_deletion_retention_check` all present | **PARTIAL_OR_INCOMPATIBLE** — the flow exists, three helpers do not |
| **Insert/tenant hardening** (`20260914190000`, `20260914192000`, `20260914195000`) | `enforce_tenant_insert_ownership`, `enforce_operational_insert_boundary`, `enforce_subscription_checkout_rate_limit`, `record_announcement_view` | none found by name. 280 user triggers and 1,295 policies exist live, so equivalent enforcement **may** exist under other names | **UNVERIFIED** — do not call this absent without reading the trigger bodies |
| **Comment intelligence** (`20261008200000`) | `comment_attachments` (table), `notify_comment_mentions`, `sanitize_comment_mentions` | none | **ABSENT** — and the frontend reads the table, so this is a broken page |
| **Meeting recordings** (`20260818500000`) | `expire_recordings`, `list_recordings` | `finalize_recording`, `generate_recording_signed_url` present | **PARTIAL_OR_INCOMPATIBLE** |
| **Platform health** (`20260921100000`) | `run_platform_health_check` | none | **ABSENT** |
| **Reporting manager** (`20261008210000`) | `set_reporting_manager` | none. The nearest name match (`get_events_in_range`) is unrelated | **ABSENT** |
| **Usage telemetry** (`20260101000007`) | `usage_cross_business_adoption` | none | **ABSENT** (builder-only analytics) |
| **Stock reconciliation** (`20260909235950`) | `avenize_post_stock_reconciliation` | `avenize_release_stock_reservation`, `record_reconciliation` | **UNVERIFIED** — different verbs, needs a body read |

---

## 3. Confirmed defects, in priority order

1. **`staff_contracts.business_id` is selected by the frontend and defined by no
   migration.** This is a repository defect, reproducible on any environment.
   One-line fix in the frontend or a column added to the chain.
2. **`comment_attachments` and its two helpers are absent live** while the
   frontend reads the table. Comments with attachments is a broken page on
   production today.
3. **Sarah daily quota is absent live.** `consume_sarah_daily_quota` is the cost
   governor for the AI surface. If nothing else enforces it, the per-business
   daily cap described in the contract is not in force.
4. **13 frontend columns are deployment drift.** All are defined in the chain;
   none are applied. These are the "page loads but shows an empty state" class.

## 4. Naming differences, not defects

- `cost_governor` — one function with two overloads replaces nine objects. The
  capability exists; the contract shape does not.
- `can_access_channel` → `is_channel_member` (established in the predecessor
  document): the channel policy cycle is broken by a `SECURITY DEFINER` helper
  under a different name.
- Account deletion: three of six functions absent, the core flow present.

## 4a. Tenant isolation: checked, and clean

Every base table in schema `public` was checked for `relrowsecurity` and for
policy coverage.

| Measure | Value |
|---|---|
| Base tables live | 538 |
| RLS **disabled** | **0** |
| RLS enabled with zero policies (deny-all) | 1 (`security_audit_log`, not frontend-referenced) |

`security_audit_log` is deny-all to every client, which matches the repository's
stated intent — audit rows are written by triggers and read by the service role,
never by a browser. It is recorded here as an observation, not a defect.

No table the application reads is missing RLS. This is the one dimension where
live is unambiguously sound, and it is worth stating because it is the failure
this repository has feared most. It does not follow that the *policies* are
correct — that needs a semantic diff against the repository's policy manifest,
which this pass did not do.

## 5. Not established by this pass

- **Column types, nullability, defaults, constraints and indexes** were not
  compared. Existence of a column does not mean it has the right type. This is
  the largest remaining gap in the evidence.
- **Function bodies** were not read for equivalence. A name match is not
  behavioural equivalence; where a candidate was found, the classification says
  `PARTIAL_OR_INCOMPATIBLE` or `UNVERIFIED`, never `BEHAVIOURALLY_EQUIVALENT`.
- **RLS policy semantics** were not compared to the repository's. 1,295 policies
  exist live; the repository's policy manifest was not diffed against them.
- **Grants** beyond existence were not audited.

## 6. Corrective actions

| # | Action | Why |
|---|---|---|
| 1 | Fix `staff_contracts.business_id` in the frontend | Only defect that is wrong everywhere |
| 2 | Apply the comment-attachment migration | Broken page on production |
| 3 | Confirm whether Sarah's daily quota is enforced by anything live | Cost exposure if not |
| 4 | Decide the 13 drift columns: apply, or delete the frontend references | Each is an empty-state bug |
| 5 | Next probe: column **types and nullability** for the 246 frontend tables | Existence is not compatibility |

Do not declare convergence. 90.1% object presence with 14 application-visible
breaks and unmeasured column types is not convergence; it is a measured starting
point.

