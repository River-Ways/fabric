# CL-53 — per-object restore-or-retire dossier

**Status:** OPEN (P0). Measurement complete; disposition per object below.
**Measured:** 2026-10-16 against `app.avenize.com` with the publishable key
(read-only; RLS is the boundary). **No production writes.**
**Companion docs:** `CL53_CONTRACT_SCOPE_DISPOSITION.md` (the scope argument),
`CL53_CONTRACT_SCOPE_CLASSIFICATION.json` (the machine-readable measurement).

This document answers the remaining CL-53 question — *for each of the 42
contract objects that stay absent after the reviewed apply set, is the correct
action to restore it or to retire it?* — with one row per object, a disposition,
and the evidence behind it.

---

## 1. Why this is a dossier and not a count

42 absent objects with no observed live impact is not a resolution. An object can
be absent and still be the right thing to ship; it can also be absent because a
migration silently failed. Those two look identical from a count. The difference
is whether anything depends on the object and whether that dependency is itself
live — so every row below carries its dependency evidence.

The decisive test is **not** "is it referenced in the repo" (most are). It is:

> Does a **live** function read this table, unguarded?

A dependency only bites when the depending function is itself deployed. An absent
function cannot raise: calling it fails at the RPC layer first. So the
classification is:

| Impact | Meaning | Correct action |
| --- | --- | --- |
| `LIVE_DEFECT` | A **live** function reads this absent object unguarded | **Restore immediately** |
| `DORMANT` | Referenced only by functions that are **also absent** | **Restore the table with its dependent function**, or retire both |
| `NO_CURRENT_CONSUMER` | No function and no app code references it | **Retire** (or restore if the feature is planned) |

---

## 2. Headline result

| Measure | Value |
| --- | --- |
| Contract objects reviewed (tables/views) | 44 absent at measurement |
| Restored by the reviewed apply set | 2 |
| **Still absent** | **42** |
| `LIVE_DEFECT` | **0** |
| `DORMANT` (restore-with-dependent, or retire) | **11** |
| `NO_CURRENT_CONSUMER` (retire candidate) | **31** |
| Frontend-referenced among the 42 | **0** |
| App-referenced among the 42 | **0** |

**The 0 `LIVE_DEFECT` figure is a real measurement, not an assumption**, and it
survives the adversarial checks in §5.

---

## 3. Disposition — the 11 `DORMANT` objects

Each is referenced by at least one function that is **also absent**. Restoring
the table alone changes nothing (nothing live reads it); restoring the table
*without* its dependent function would leave the object still unused. These are
therefore **paired** dispositions: restore the table together with its dependent
function, or retire both.

| Object | Kind | Defined in | Deps | Dependent function(s) | Disposition |
| --- | --- | --- | --- | --- | --- |
| `escalation_paths` | table | `023_company_home_blocks.sql` | 1 | trigger_escalation | RESTORE + DEPENDENT |
| `organogram_nodes` | table | `023_company_home_blocks.sql` | 1 | sync_organogram | RESTORE + DEPENDENT |
| `reporting_structure` | table | `023_company_home_blocks.sql` | 4 | get_direct_reports, get_full_team, set_reporting_manager, sync_organogram | RESTORE + DEPENDENT |
| `reporting_updates` | table | `023_company_home_blocks.sql` | 2 | generate_reporting_update, trigger_escalation | RESTORE + DEPENDENT |
| `user_engagement` | table | `037_analytics_events_system.sql` | 3 | update_daily_activity, update_user_engagement, update_user_streak | RESTORE + DEPENDENT |
| `budget_transactions` | table | `039_operations_backbone.sql` | 1 | intelligence_early_warnings | RESTORE + DEPENDENT |
| `cost_governor_limits` | table | `20260824170000_cost_governor.sql` | 1 | cost_governor_limit_for | RESTORE + DEPENDENT |
| `customer_cost_ledger` | table | `20260824170000_cost_governor.sql` | 1 | cost_governor_compute_ledger | RESTORE + DEPENDENT |
| `provider_cost_catalog` | table | `20260824170000_cost_governor.sql` | 1 | cost_governor_compute_ledger | RESTORE + DEPENDENT |
| `provider_module_map` | table | `20260824170000_cost_governor.sql` | 1 | cost_governor_rollup | RESTORE + DEPENDENT |
| `usage_meter_monthly` | table | `20260824170000_cost_governor.sql` | 3 | cost_governor_compute_ledger, cost_governor_limit_for, cost_governor_rollup | RESTORE + DEPENDENT |

Verified for every row above: the named dependent function is **absent** from
`supabase/contract/live_functions.txt`, so no live caller can reach the absent
table today. (`update_user_engagement` appears live under a **different,
4-argument signature** whose body does not reference the table — see §5.3.)

---

## 4. Disposition — the 31 `NO_CURRENT_CONSUMER` objects

No function in any migration references them and no frontend or app code calls
them. They are **retire candidates**: absent from production, unreferenced by
live code, and their absence has no observed effect.

Retiring is the honest disposition **only if** the feature is genuinely not
planned. Where a feature is planned, the object should be restored *with* its
feature, not left as a half-applied migration. That decision is a product call,
not an engineering one, so each row records the defining migration so the owner
of that feature can decide.

| Object | Kind | Defined in | Deps | Dependent function(s) | Disposition |
| --- | --- | --- | --- | --- | --- |
| `department_members` | table | `023_company_home_blocks.sql` | 0 | — | RETIRE |
| `cost_allocations` | table | `031_business_infrastructure.sql` | 0 | — | RETIRE |
| `staff_branch_assignments` | table | `031_business_infrastructure.sql` | 0 | — | RETIRE |
| `staff_documents` | table | `032_fix_plan_pricing.sql` | 0 | — | RETIRE |
| `analytics_summary` | table | `037_analytics_events_system.sql` | 0 | — | RETIRE |
| `feature_adoption` | table | `037_analytics_events_system.sql` | 0 | — | RETIRE |
| `api_usage` | table | `038_critical_infrastructure.sql` | 0 | — | RETIRE |
| `currency_balances` | table | `038_critical_infrastructure.sql` | 0 | — | RETIRE |
| `rate_limits` | table | `038_critical_infrastructure.sql` | 0 | — | RETIRE |
| `validation_rules` | table | `038_critical_infrastructure.sql` | 0 | — | RETIRE |
| `approval_templates` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `asset_assignments` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `asset_depreciation` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `attendance_settings` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `attendance_summary` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `booking_conflicts` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `budget_allocations` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `email_variables` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `leave_request_history` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `property_enquiries` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `property_inspections` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `resource_availability` | table | `039_operations_backbone.sql` | 0 | — | RETIRE |
| `email_bounces` | table | `040_payments_email_whatsapp.sql` | 0 | — | RETIRE |
| `email_clicks` | table | `040_payments_email_whatsapp.sql` | 0 | — | RETIRE |
| `whatsapp_optins` | table | `040_payments_email_whatsapp.sql` | 0 | — | RETIRE |
| `whatsapp_templates` | table | `040_payments_email_whatsapp.sql` | 0 | — | RETIRE |
| `vendor_invoices` | table | `045_purchase_vendor_workflow.sql` | 0 | — | RETIRE |
| `unified_maintenance` | view | `054_maintenance_unification.sql` | 0 | — | RETIRE |
| `platform_error_ingest_limits` | table | `20261014152000_platform_error_ingest_reconciliation.sql` | 0 | — | RETIRE |
| `inventory_categories` | table | `998_create_all_missing_tables.sql` | 0 | — | RETIRE |
| `ticket_comments` | table | `998_create_all_missing_tables.sql` | 0 | — | RETIRE |

Two of these (`inventory_categories`, `ticket_comments`) come from
`998_create_all_missing_tables.sql`, whose `CREATE TABLE IF NOT EXISTS` is a
no-op wherever an earlier migration already created the table — the documented
shadowed-definition class. Their absence is consistent with that, not with a
failed apply.

---

## 5. Why `LIVE_DEFECT = 0` is trustworthy (adversarial checks)

### 5.1 The reviewed apply set cannot *create* a live defect

The dangerous case is not "an object is missing" but "applying the set restores a
**depending function** while its table stays absent", which would turn a dormant
pair into a live defect. Checked directly: **none** of the 31 migrations in
`reviewed_apply_set` defines any of the 13 dependent functions
(`intelligence_early_warnings`, `cost_governor_*`, `trigger_escalation`,
`sync_organogram`, `set_reporting_manager`, `get_direct_reports`,
`get_full_team`, `generate_reporting_update`, `update_user_engagement`,
`update_user_streak`, `update_daily_activity`). The set is table-and-column
repair plus authz closure; it does not deploy the dependent functions.

### 5.2 The depending functions are genuinely absent live

Each of the 13 dependent names was checked against
`supabase/contract/live_functions.txt` (516 recorded live functions). Twelve are
absent. The one apparent exception is handled next.

### 5.3 The `update_user_engagement` signature trap — checked, and the classifier is right

`update_user_engagement` **is** live, and `user_engagement` **is** absent, which
looks exactly like a fourth live defect of the class that hid the third
(`get_org_chart()` absent vs `get_org_chart(uuid)` present). It is not one:

- Live signature: `update_user_engagement(p_user_id uuid, p_session_id text,
  p_event_type text, p_duration_seconds int)` — **4 arguments**.
- The migration that defines the table (`037_analytics_events_system.sql`) defines
  a **5-argument** overload whose body does `SELECT * INTO v_engagement FROM
  user_engagement`.
- The live 4-argument body is defined by
  `20260902084834_fix_update_user_engagement_rpc_call.sql` and **never references
  the table** (verified: the only two textual matches for `user_engagement` in
  that file are the function name itself).

So the table is not read by any live function. The classifier's signature-aware
`is_live()` correctly returned not-live for the 5-argument overload — the same
precision added when the third defect was found. Had the classifier compared by
name only, this row would have been mislabelled `LIVE_DEFECT` and produced a
false positive.

### 5.4 No frontend or app consumer

`frontend_referenced` is `false` and `app_referenced_by` is empty for **all 42**
objects. Nothing the application can reach reads them.

---

## 6. What remains to close CL-53

The scope question is now measured, and the disposition is per object:

1. **`LIVE_DEFECT = 0`** — nothing live is broken by the 42 absences. This is the
   finding that keeps the absences from being launch-blocking on their own.
2. **11 `DORMANT` objects** need a *paired* decision (restore table + dependent
   function, or retire both). Restoring a table alone is a no-op.
3. **31 `NO_CURRENT_CONSUMER` objects** need a retire-or-plan decision from the
   owning feature, not an engineering default.
4. The **reviewed apply set does not, and cannot, create a live defect** when
   applied (§5.1).

**CL-53 therefore closes as a scope question once the 11 paired dispositions and
31 retire/plan decisions are recorded** — it does not require restoring 42
objects to production, and restoring them blindly would add unused schema without
reducing risk.

**Still blocking the advertising gate:** production convergence itself (the
reviewed apply set has not been applied — no production writes authorised) and
the standing credential-gated items. Absent-but-unconsumed objects are a
documented, bounded condition, not a hidden failure.

---

## 7. Disposition record (the deliverable for priority 1)

Every row above now carries a recorded disposition in
`docs/operations/CL53_DISPOSITIONS.json`, generated by
`scripts/record_cl53_dispositions.py` (no network; read-only over committed
artifacts). It keeps three things distinct:

| Field | Meaning |
| --- | --- |
| `engineering_determination` | What the evidence supports: `RESTORE_PAIRED` or `RETIRE_SAFE` |
| `owner_decision` | **`PENDING` on every row** — CL-53's open question is a product call |
| `guarded_live_readers` | Live functions that read the object and are kept safe only by a `to_regclass` guard |

Summary: **42 objects · 11 `RESTORE_PAIRED` · 31 `RETIRE_SAFE` · 2 with a
load-bearing guard · 42 owner decisions PENDING**, grouped by owning area
(Operations 13, People/HR 6, Platform 13, Growth 4, Analytics 3, Finance 1, plus
the shadowed-definition pair).

`owner_decision: PENDING` is deliberate, not a placeholder: silently retiring or
restoring schema would convert a measured gap into an unmeasured one. The
engineering determination says what *can* be done safely; the product owner says
what *should* be.

### The 2 load-bearing guards — do not revert them

`reporting_structure` and `department_members` are read by the **live** functions
`my_context` and `get_org_chart`, which are safe only because
`zzz…z_org_context_tolerate_absent_tables.sql` wraps each read in
`IF to_regclass(...) IS NOT NULL`. Reverting the guard without restoring the table
would re-introduce the live defect. The record names this per row so the pairing
survives a future edit.

### A defect in the *recorder*, caught by reusing the classifier's parser

The first version of the recorder detected guarded readers with a regex over whole
migration files, which attributed every object mentioned anywhere in a file to
every function defined in it — it reported **4** guarded rows, wrongly claiming
`get_org_chart` reads `inventory_categories` (that name appears only in a `DO`
block). Reusing the classifier's own `function_bodies()` parser dropped the count
to the true **2** and correctly cleared `usage_meter_monthly` (the live
`cost_governor` is a stub that does not read it; the three overloads that do are
all absent).

**Lesson: when a second tool explains the output of a first, parse with the first
tool's parser.** A weaker reimplementation silently disagreed with the
measurement it was meant to annotate — the same class of error as the name-only
liveness filter, caught this time before it shipped.
