# Developer 3 — Journey Surface Audit (2026-10-26, read-only)

Scope: the schema dimension of the journey audit, executed read-only against the
live database because the authoritative candidate SHA is still unavailable. This
is the part of the audit that does not require the candidate.

Tool: `scripts/audit_journey_columns.py` (new). It reuses
`verify_production_columns.py`'s extraction logic unchanged, so the two agree on
what the frontend references; only the probe mechanism differs. The existing
script probes live PostgREST and needs a publishable key, which is not available
here. This one reads the database catalog via `SUPABASE_DB_URL`, so it works with
only the DB credential and cannot be fooled by a stale deployed bundle.

Read-only: the session is opened `readonly=True, autocommit=True`. No DDL, no DML.

## Result

```
frontend references: 865 (table, column) pairs across 246 tables
  OK                 838
  DEPLOYMENT_DRIFT    25
  SCHEMA_DEFECT        0
  UNKNOWN_TABLE        2
```

`SCHEMA_DEFECT = 0` is a genuinely good result: every column the frontend reads
is defined by a committed migration. There is no frontend code reading a column
that the schema never defines. The 2026-10-13 session found 6 such defects; they
are fixed.

## The finding that matters: replaying the chain does NOT fix 5 of these

Every affected table **already exists live with a reduced column set** — 3
columns where the migration defines 10+. That is the shadowed-shape class:
`CREATE TABLE IF NOT EXISTS` was a silent no-op because an earlier migration
created the table with a different shape, so the canonical columns never landed.

| Table | live cols |
| --- | --- |
| `reporting_channels` | 3 |
| `activity_timeline` | 3 |
| `comments` | 3 |
| `cost_centers` | 3 |
| `staff_benefits` | 3 |
| `demand_activity` | 3 |
| `business_branding` | 10 |
| `meeting_captures` | 12 |
| `self_audit_findings` | 12 |

I classified each drift by whether the chain can actually repair it:

| Repair path | Count |
| --- | --- |
| Has an `ALTER TABLE ... ADD COLUMN IF NOT EXISTS` somewhere in the chain | 20 |
| **No repair path — only ever `CREATE TABLE IF NOT EXISTS` (a no-op)** | **5** |

The 5 with no repair path are all `reporting_channels`:

```
reporting_channels.channel_type     defined only in 023_company_home_blocks.sql
reporting_channels.name             defined only in 023_company_home_blocks.sql
reporting_channels.description      defined only in 023_company_home_blocks.sql
reporting_channels.frequency        defined only in 023_company_home_blocks.sql
reporting_channels.auto_generate    defined only in 023_company_home_blocks.sql
```

Verified: the only `ALTER TABLE reporting_channels` in the entire chain is
`ENABLE ROW LEVEL SECURITY` (023 line 432). No migration adds these columns.

**Consequence for Developer 2:** applying the approved migration set will leave
`reporting_channels` with 3 columns. The reporting-channel feature — the one my
Organogram fix gates on a capability probe — **cannot be enabled by any existing
migration**. It needs a new `ALTER TABLE ... ADD COLUMN` repair migration, or the
feature stays permanently gated.

This is exactly the distinction the brief asked for: "confirm it remains closed
in the target database". `reporting_channels` does not close.

## Why the Organogram fix is correct as written

`src/pages/Organogram.tsx` gates the reporting-channel UI on a capability probe
of exactly the five missing columns and surfaces an explanation instead of a
failure. Given that no repair path exists, that is not a workaround — it is the
permanently correct behavior for this table. If a repair migration is later
written, the probe starts passing and the feature enables itself with no frontend
change.

## Also unresolved

`comment_attachments` is absent from the live database entirely (2 referenced
columns). Same class; already on the standing drift ledger.

## Validation of the classifier

A loose regex would misclassify a real defect as mere deployment drift, which
would hide a blocker. Checked the four riskiest classifications by hand:

- `reporting_channels.channel_type` — genuinely in 023's `CREATE TABLE` body. Correct.
- `staff_benefits.staff_id` — 032 creates the table with `staff_id`, and the live
  table has only 3 columns, so this is genuine shadowing. Correct.
- `cost_centers.name/code` — a real `ALTER TABLE ... ADD COLUMN IF NOT EXISTS`
  exists in `20261016120000_convergence_residual_column_repair.sql`. Correct.
- `demand_activity.*` — the `20260903150000` `CREATE TABLE` body includes all five
  columns. Correct.

Negative control: injected `.select('id, absolutely_not_a_real_column_xyz')` into
`Meetings.tsx`; the audit reported `SCHEMA_DEFECT 1` naming that column, then the
file was restored (`git diff` empty). The script detects a genuine defect rather
than absorbing it as drift.

## Status

| Item | Status |
| --- | --- |
| Journey surface column audit (live, read-only) | **PASS** — 865 pairs checked |
| Frontend columns with no schema definition | **PASS** — 0 |
| Drift fixable by the migration chain | 20 of 25 |
| `reporting_channels` 5 columns | **FAIL** — no repair path exists |
| `comment_attachments` | **BLOCKED** — table absent, on standing ledger |
| Broad journey audit (behaviour, not schema) | **BLOCKED** — needs candidate + migrated DB |

Environment: this section is **live, read-only**. It is not a substitute for
behavioural verification, which remains blocked. No production write, migration,
deploy, merge, or billing change. Ads Gate: **NO-GO**.
