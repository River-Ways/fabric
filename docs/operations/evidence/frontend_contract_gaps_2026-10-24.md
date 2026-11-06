# Frontend column contract: 93 references absent from production

Date: 2026-10-24. Candidate branch: `reconcile/final-candidate`.

This is the finding that matters most from the convergence work, and it is larger
than the convergence plan it came out of.

## What I did

The convergence plan was validated against `column_drift_report.json`. That file
records its own provenance:

```
_provenance: reconstructed from the committed convergence plan, NOT a live probe
summary: {drift: 16, ok: 0, probed: 16, unknown: 0}
```

It probed 16 columns and reconstructed the rest from the plan itself. So the plan
was checked against its own contents. `verification_report.json` compounds this:
`missing: 0` sitting next to `unknown: 556`.

I measured instead. `scripts/audit_frontend_contract.py` reads the production
column inventory and every column reference in `src/`, and reports the
difference. It covers three reference kinds, because they fail differently:

- **select** — `.from(t).select('a, b, c')` fails the read outright
- **filter** — `.from(t).eq('a', ...)` fails the query
- **write** — `.from(t).insert/update/upsert({ a: ... })` fails the mutation

Embedded relations (`staff:staff_id(name)`) and aliases (`summary:context`) are
resolved rather than counted as columns. Nested object literals are excluded:
`LeadCapture.tsx` writes `metadata: { user_agent: ... }`, where `metadata` is the
column and `user_agent` is a key inside it.

Both exclusions matter. My first pass counted `staff.description` in `People.tsx`
as missing, but the statement selects `functional_roles.description`. A false
positive in a report like this is as damaging as a missed one, so the tool
resolves aliases and nesting rather than guessing.

## Result

```
checked 2733 column references against 545 production tables
93 distinct (table, column) references are absent from production
```

Split by whether the column is declared anywhere in the migration chain:

| Category | Count | Meaning |
|---|---|---|
| Declared in the chain, never applied to production | 90 | Convergence gap |
| Declared nowhere | 3 | Frontend or chain bug, needs a decision |

All 93 were confirmed absent against **live production** read-only, not just
against the local dump.

### The 90 convergence gaps, by table

| Table | Missing columns |
|---|---|
| comments | 9 |
| activity_timeline | 7 |
| business_branding | 6 |
| leave_requests | 6 |
| reporting_channels | 6 |
| approval_actions | 5 |
| demand_activity | 5 |
| expense_claims | 5 |
| company_documents | 4 |
| user_learning | 4 |
| cost_centers | 3 |
| self_audit_findings | 3 |
| user_xp | 3 |
| announcement_views, assets, budgets, leads, leave_types, teams | 2 each |
| compliance_items, issues, job_postings, meeting_captures, notification_preferences, notifications, process_workflows, recruitment_stages, resource_bookings, staff_benefits, tickets, user_achievements | 1 each |

Same root cause as the five prerequisites, at scale: `CREATE TABLE IF NOT EXISTS`
silently skipped on tables that predate the migration declaring their full shape,
so the later columns were never added. `038_critical_infrastructure.sql` declares
`comments` and `activity_timeline` with columns live production does not have;
`039_operations_backbone.sql` does the same for `leave_requests`, `cost_centers`
and others.

The plan covered 16 of these. The remaining 74 were never in scope, because the
report they came from was reconstructed rather than measured.

### The 3 undeclared references

| Reference | Where | What it is |
|---|---|---|
| `approval_requests.entity_type` | `src/lib/approvalWorkflow.ts:182` | Written on insert. No table in the chain has this column. |
| `approval_requests.rule_id` | `src/lib/approvalWorkflow.ts:188` | Written on insert and filtered on. No table has it. |
| `staff_contracts.business_id` | `src/pages/HumanResources.tsx:100` | Filtered on. Live `staff_contracts` has 9 columns and no `business_id`; tenancy is via `staff_id`. |

These are not convergence gaps. Either the column should exist and no migration
ever declared it, or the frontend is wrong. `staff_contracts.business_id` looks
like the second: the table is reached through `staff_id`, so filtering on a
non-existent `business_id` returns an error and the HR dashboard contract count
reads as zero. I have not changed these, because deciding which side is wrong is
the same class of decision the owner made for `staff.functional_role_id`.

## Why this is the headline

The convergence rehearsal I ran passes: the reviewed apply set now applies
28 of 29 against a production restore, and the one failure is a proven restore
artifact. That closes the migration-runner problem.

This is a different problem, and a worse one. These columns are not needed by the
apply set — it applies cleanly without them. They are needed by the **frontend at
runtime**. Every one is a feature that fails when a customer uses it: comments and
activity timelines, leave requests, expense claims, approval actions, gamification,
reporting channels, budgets, company documents.

So the honest position is that the database is ready to converge, and the
application still cannot run its full surface against the converged database. A
passing migration rehearsal does not change that.

## Recommendation

Extend the convergence plan with the 90 declared columns, as additive
`ADD COLUMN IF NOT EXISTS` statements drawn from each defining migration, and
rehearse. This is mechanical but not trivial: each column needs its declared type
and defaults, and several need care about NOT NULL and foreign keys.

Decide the 3 undeclared references separately. I would treat
`staff_contracts.business_id` as a frontend bug, and `approval_requests.entity_type`
and `rule_id` as columns the chain should declare, but that is a judgement the
owner should confirm.

Do not treat the convergence plan as complete until the 90 are in it. The plan
passing its own check is not evidence, because its check was reconstructed from
the plan.

## Not done, deliberately

- No production migration, write, deployment or merge.
- No change to the 3 undeclared references; they need a decision first.
- No change to the frontend for the 90; they need the columns, not workarounds.

## Status

Convergence prerequisites: **repaired**, rehearsal passing. Database convergence:
**ready for an authorized operation**, not applied. Frontend runtime contract:
**93 gaps found, 0 fixed, P0**. CL-12 / CL-53 remain **OPEN, P0**. Paid ads
remain **NO-GO**.
