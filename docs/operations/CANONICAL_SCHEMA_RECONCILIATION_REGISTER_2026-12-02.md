# CANONICAL SCHEMA RECONCILIATION REGISTER — 2026-12-02

**Method:** expected columns parsed from `CREATE TABLE` + `ALTER TABLE ... ADD COLUMN`
across 469 migrations; live columns from `information_schema.columns`; frontend columns
extracted with the repository's own `scripts/verify_production_columns.py`.

**Read-only.** No DDL, DML, migration or repair. Baseline `4da6a7b`.

## Coverage — all 246 frontend tables accounted for

| Class | Tables | Meaning |
|---|---|---|
| `ABSENT_LIVE` | 1 | does not exist live at all |
| `MIGRATION_CANONICAL` | 7 | the frontend needs columns live does not have, and the chain defines them |
| `COMPATIBILITY_REQUIRED` | 13 | live and the chain each hold columns the other lacks — both representations exist |
| `VIEW_UNPARSED` | 5 | a view, not a table; its definition was not compared |
| `LIVE_CANONICAL` | 61 | live serves the app; the chain declares columns live does not have and nothing needs them |
| `MATCH` | 159 | live satisfies the chain declaration for the columns the app uses |
| **Total** | **246** | |

## Classification rule

```
frontend_missing = frontend columns - live columns
if frontend_missing: MIGRATION_CANONICAL when the chain defines every one of them
elif expected_missing and live_only: COMPATIBILITY_REQUIRED
elif expected_missing: LIVE_CANONICAL
else: MATCH
```

`LIVE_CANONICAL` is not a defect. It means the live design is what the product runs on and the
chain's declaration is stale for that table. It becomes a defect only if a future migration
adds the chain's columns beside the live ones, producing two representations of one fact.

## MIGRATION_CANONICAL — the 7 tables where the app is broken now

These need columns the chain defines and live lacks. Applying their owning migration is the
fix; the migration is named in the predecessor document.

| Table | Frontend needs, live lacks | Chain columns missing | Live-only columns |
|---|---|---|---|
| `activity_timeline` | entity_type | 13 | 0 |
| `business_branding` | custom_name, custom_tagline | 20 | 2 |
| `comments` | entity_type | 13 | 0 |
| `cost_centers` | name | 4 | 0 |
| `demand_activity` | action, details, entity_id, entity_type, lead_id | 6 | 0 |
| `meeting_captures` | deleted_at | 7 | 0 |
| `staff_benefits` | staff_id | 6 | 1 |

## COMPATIBILITY_REQUIRED — 13 tables with two representations

Both sides hold columns the other does not. **No action may be taken on these without an
explicit mapping decision**, because adding the chain's columns creates a second copy of a
fact that already exists under another name.

| Table | Chain columns missing live | Live-only columns |
|---|---|---|
| `account_deletion_requests` | 8 | 3 |
| `analytics_events` | 9 | 1 |
| `announcement_views` | 2 | 1 |
| `attendance_records` | 3 | 15 |
| `expense_claims` | 9 | 1 |
| `kpi_metrics` | 8 | 1 |
| `meetings` | 5 | 9 |
| `payments` | 3 | 4 |
| `payroll_runs` | 2 | 2 |
| `staff` | 2 | 2 |
| `staff_assignments` | 7 | 6 |
| `user_xp` | 4 | 2 |
| `vat_records` | 1 | 5 |

## VIEW_UNPARSED — 5 views

`approval_requests`, `entity_freshness_status`, `forecast_integrity`, `pre_call_briefing`, `smart_call_list`

These are views. Their column lists exist live but their definitions were not compared to
the chain. Classifying them needs `pg_get_viewdef` against the defining migration.

## ABSENT_LIVE — 1 table

`comment_attachments` — created by `20261008200000`, absent live, and read by
`CommentsAndTimeline.tsx`. See the WS3 readiness package.

## LIVE_CANONICAL — 61 tables

Recorded as live-authoritative. They are listed in `schema_reconciliation_register.json`
with their column counts. **Do not apply chain migrations to these tables** until a
per-table decision is recorded: the chain's columns are not what production runs on.

| Table | Live cols | Chain cols | Chain cols missing live |
|---|---|---|---|
| `announcements` | 14 | 27 | 13 |
| `api_keys` | 17 | 19 | 2 |
| `approvals` | 12 | 13 | 1 |
| `asset_categories` | 6 | 10 | 4 |
| `assets` | 17 | 30 | 13 |
| `audit_logs` | 12 | 21 | 9 |
| `bank_accounts` | 10 | 12 | 2 |
| `branches` | 8 | 11 | 3 |
| `budgets` | 3 | 16 | 13 |
| `commission_rules` | 8 | 9 | 1 |
| `commissions` | 7 | 13 | 6 |
| `company_documents` | 7 | 16 | 9 |
| `compliance_items` | 8 | 14 | 6 |
| `creditors` | 9 | 11 | 2 |
| `debtors` | 11 | 12 | 1 |
| `departments` | 12 | 21 | 9 |
| `document_folders` | 7 | 8 | 1 |
| `documents` | 12 | 28 | 16 |
| `equipment` | 7 | 10 | 3 |
| `events` | 44 | 53 | 9 |
| `expense_categories` | 6 | 11 | 5 |
| `feature_flags` | 13 | 15 | 2 |
| `functional_role_tools` | 3 | 4 | 1 |
| `functional_roles` | 6 | 7 | 1 |
| `invites` | 10 | 12 | 2 |
| `issues` | 8 | 20 | 12 |
| `job_applications` | 7 | 13 | 6 |
| `job_postings` | 9 | 12 | 3 |
| `jobs` | 18 | 19 | 1 |
| `kb_pages` | 18 | 19 | 1 |
| `leads` | 15 | 20 | 5 |
| `lease_agreements` | 21 | 22 | 1 |
| `leave_balances` | 9 | 10 | 1 |
| `leave_requests` | 15 | 20 | 5 |
| `leave_types` | 14 | 15 | 1 |
| `liabilities` | 8 | 14 | 6 |
| `loans` | 12 | 22 | 10 |
| `maintenance_requests` | 3 | 17 | 14 |
| `notification_preferences` | 29 | 47 | 18 |
| `notifications` | 30 | 36 | 6 |
| `performance_reviews` | 13 | 35 | 22 |
| `process_workflows` | 6 | 8 | 2 |
| `properties` | 22 | 35 | 13 |
| `recruitment_stages` | 3 | 5 | 2 |
| `recurring_expenses` | 9 | 12 | 3 |
| `rent_payments` | 11 | 17 | 6 |
| `reporting_channels` | 3 | 25 | 22 |
| `resource_bookings` | 7 | 19 | 12 |
| `resources` | 8 | 20 | 12 |
| `staff_commissions` | 7 | 14 | 7 |
| `staff_contracts` | 9 | 12 | 3 |
| `staff_functional_roles` | 3 | 4 | 1 |
| `standard_procedures` | 9 | 19 | 10 |
| `stock_movements` | 13 | 14 | 1 |
| `tasks` | 25 | 26 | 1 |
| `teams` | 7 | 11 | 4 |
| `tickets` | 20 | 21 | 1 |
| `time_entries` | 20 | 23 | 3 |
| `user_achievements` | 17 | 19 | 2 |
| `user_learning` | 12 | 27 | 15 |
| `user_mfa` | 9 | 13 | 4 |

## MATCH — 159 tables

Every column the chain declares exists live, and every column the frontend reads exists.
Listed in the JSON artifact; not repeated here.

## What this register does not establish

- **Types, nullability, defaults, constraints, indexes, foreign keys.** Column names only.
- **RPC and edge-function dependencies.** A table can be `MATCH` at column level and still
  break an RPC that reads a column the frontend never selects.
- **Row-level security semantics.** 538 tables have RLS enabled; whether each policy scopes
  correctly was not diffed.
- **Views.** Five were classified as views and not compared.
