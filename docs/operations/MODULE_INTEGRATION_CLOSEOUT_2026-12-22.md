# Module Integration Closeout — 2026-12-22

Scope: the release mission's functional-completeness responsibility — CRM,
Projects, Inventory, Automations, shared workflows, Finance/operational
integration, and the Tasks/Calendar/People/Knowledge connections.

The claim under test is narrow and testable: **Avenize behaves like one
connected operating platform, not a collection of disconnected modules.**

Everything below was reproduced against a database built from the full
migration chain before it was fixed, and is asserted afterwards by
`tests/database/45_module_integration_acceptance.sql`.

---

## 0. Why the existing gates could not see any of this

| Gate | What it proves | Why these defects survived it |
| --- | --- | --- |
| `tsc` | the code compiles | every page compiled; the pages disagreed |
| unit suite | pure functions behave | no unit test crosses two modules |
| schema drift | a referenced object has a migration | `jobs`, `projects`, `cashflow` all exist |
| production contract | an object exists under its canonical signature | existence is not connectivity |
| RLS suites | one tenant cannot read another | the defect was inside a single tenant |
| UX suites | the pages render | a page can render an honest empty state forever |

The missing gate is a **journey**: drive one module's real operation, then read
the row a *different* module reads. That is what `45_...` now does, and it is
wired into `ci.yml` and `scripts/verify-local-ci.sh`.

---

## 1. Projects wrote a table the rest of the product never read

**Symptom.** A business creates projects in the Projects module. The Dashboard
"Active Projects" KPI stays at 0. CapacityPlanning's project picker is empty.
`tasks.project_id` has nothing to point at. The `ProjectDelayed` detector and
the `project_created` / `project_completed` lifecycle events never fire.

**Measured before the fix** (fresh chain, no closeout migration):

```
insert into jobs (...) values (..., 'enquiry');   -- the Projects module's write
 jobs | projects
------+----------
    1 |        0
```

**Root cause.** Two parallel entities for one business fact:

- `projects` — `002_frontend_compat.sql`, `status IN (active, done, on_hold, cancelled)`, written only by the template flow (`create_project_from_template`).
- `jobs` — `046_missing_table_backfill.sql`, a construction pipeline with `stage`, `client_name`, `job_number`, written by `ProjectsNigeria.tsx`.

Nothing bridged them. `ProjectsNigeria.tsx` is the page behind `/app/projects`,
so the module users actually use produced rows only the construction board could
see.

**Fix.** `jobs` becomes the delivery detail row of a canonical `projects`
record — one project entity, one identity, two levels of detail:

- `jobs.project_id` (unique, `ON DELETE SET NULL`), backfilled for existing rows.
- `sync_job_project()` (`BEFORE INSERT OR UPDATE`) creates the project on insert
  and keeps `name`, `status`, `owner_id`, `due_date` in step afterwards.
- `cancel_project_on_job_delete()` cancels the project instead of deleting it,
  because tasks, invoices and the entity graph may reference it.
- `job_stage_to_project_status()` is the single place the two vocabularies meet
  (`enquiry|quoted|approved|materials_allocated|in_progress|inspection` →
  `active`; `completed|invoiced|paid|won` → `done`; `cancelled|lost` →
  `cancelled`).

Deliberately **not** done: collapsing `jobs` into `projects`. The construction
board needs `job_number`, `client_name`, `type` and a nine-stage delivery
pipeline; `projects` carries the lifecycle every other module joins on. Deleting
either would lose real fields and real rows.

**Verified.** Acceptance J1, J2, J4, J5.

---

## 2. Five of the nine Projects pipeline stages were rejected by the schema

**Symptom.** Dragging a job to Approved / Materials Ready / Inspection /
Invoiced / Paid failed. The board offered nine columns; the database accepted
seven.

**Measured before the fix:**

```
update jobs set stage = 'approved';
ERROR:  new row for relation "jobs" violates check constraint "jobs_stage_check"
```

The stored constraint allowed `enquiry, quoted, won, in_progress, completed,
cancelled, lost` — `won`/`lost` are sales vocabulary, not construction.

**Fix.** The constraint is widened to the union of both vocabularies (the nine
board stages plus the legacy values, so existing rows and integrations stay
valid). The frontend contract test now reads `PIPELINE_STAGES` from
`ProjectsNigeria.tsx` and the `CHECK` list from the migration and fails when they
diverge — proven by removing `paid` from the constraint and watching the test
fail.

**Verified.** Acceptance J3; `moduleIntegrationContract.test.ts` (negative-tested).

---

## 3. The Dashboard counted a finished project as active

**Symptom.** `projects.status` is `active | done | on_hold | cancelled`.
`Dashboard.tsx` filtered `status !== 'completed' && status !== 'cancelled'` — and
`'completed'` is not a valid value. Every `done` project counted as active
forever.

**Fix.** `Dashboard.tsx` excludes `done`, `completed` and `cancelled` (the extra
value keeps a legacy row from inflating the count).

**Verified.** Acceptance J2; contract test asserts the filter list.

---

## 4. Automations offered five triggers that nothing ever fired

**Symptom.** A user builds "when a deal is created → create a task". The
automation never runs. No error is shown anywhere.

**Measured before the fix:**

```
 automation_runs | tasks_created | processing_error
-----------------+---------------+-------------------------------------------------------------
               0 |             0 | handler_global_business_event: function
                 |               | handler_global_business_event(unknown) does not exist
```

**Root cause.** Two layers of dead wiring:

1. `20260925002000_business_lifecycle_event_automation.sql` registered
   **17** event types against `handler_global_business_event` — a function no
   migration ever defined. Every one of those events landed on the bus, failed
   dispatch, and was marked processed.
2. Five of the thirteen trigger types the UI offers (`deal_created`,
   `task_created`, `task_due_soon`, `leave_approved`, `product_low_stock`) had no
   emitter at all.

**Fix.**

- `handler_global_business_event(p_event_id)` now exists and dispatches through
  `automation_trigger_for_event()`, which maps **only** the five orphan trigger
  types. The seven types `007_automations.sql` already wires with direct table
  triggers are deliberately absent: routing them twice would double-run every
  automation. That distinction is the reason the mapping is an allowlist rather
  than a passthrough.
- `LeaveApproved` gains an emitter (trigger on `leave_requests.status`).
- `TaskDueSoon` gains a windowed detector — "due within 24 hours" is a clock
  fact, not a row change. `detect_tasks_due_soon()` is idempotent per task per
  day; `detect_tasks_due_soon_all()` fans out; pg_cron is scheduled where the
  extension exists (guarded, same pattern as 051/092).
- The 17 registrations are pruned to the 5 the handler serves, so a registration
  can no longer resolve to a no-op that looks like a failure.

**Verified.** Acceptance J6 (CRM), J7 (Inventory), J8 (People), J9 (Tasks +
idempotency). Each asserts both the automation run and the side effect it claims.

---

## 5. Two automation actions reported success and did nothing

**Symptom.** "Update deal" and "Notify" automations showed a successful run in
the run history. Nothing was updated and nobody was notified.

**Root cause.** `execute_automation_action()` had branches for five actions. The
catalog offered six: `update_deal` had no branch at all, so the `IF/ELSIF` chain
fell through, `automation_runs.status` was set to `'success'`, and the run
reported a change that never happened. `send_notification` wrote a row to
`automation_logs` — an internal log — and never touched `notifications`.

**Fix.**

- `update_deal` is implemented (stage / probability / value / notes, scoped to
  the automation's business, raising when no deal matches).
- `send_notification` resolves a recipient staff row and inserts a real
  `notifications` row (the same table the bell reads).
- An unknown action type now **raises**, so the run is recorded as `failed`. A
  silent success is the defect this replaces.

**Verified.** Acceptance J10 (three cases: notification row created, deal
actually moved, unknown action recorded as `failed` with the reason).

---

## 6. The Cash Flow page was permanently empty and read a column that does not exist

**Symptom.** `/app/cashflow` always showed "No transactions yet", and every
total was 0 even when it had rows.

**Measured before the fix:**

```
insert into payments (business_id, amount, date) values (..., 500, CURRENT_DATE);
insert into expense_claims (...) values (..., 200, 'approved');
 cashflow_rows | payments
---------------+----------
             0 |        1
```

**Root cause.** Two independent defects on one page:

1. **No writer.** `CashFlow.tsx` read the `cashflow` table. Nothing in the
   frontend ever inserted into it; the only writer was the `add_to_cashflow`
   automation action. Finance records money in `payments`, `invoices` and
   `expense_claims` — a different set of tables.
2. **Wrong column.** The page filtered `entry.type === 'income' | 'expense'`.
   `cashflow` has `direction` (`in` / `out`) and never had a `type` column, so
   even with rows the totals would have been 0.

**Fix.** `business_cashflow(p_business_id, p_from, p_to)` composes the canonical
records at read time — payments in, approved expense claims out, plus manual
`cashflow` rows — instead of maintaining a second ledger that can drift. The page
maps `direction` and no longer queries the table directly. Membership-guarded;
verified cross-tenant returns zero rows.

The `add_to_cashflow` action now writes the canonical `cashflow` table with
`direction` derived from the automation's `type` vocabulary, so automation
entries appear on the same page.

**Verified.** Acceptance J11 (inflow 4000, outflow 1500, composed rows) and J12
(own business readable, other tenant 0 rows).

---

## 7. Findings recorded, deliberately not fixed

The generated map (`docs/architecture/MODULE_INTEGRATION_MAP.md`) is a candidate
generator, not a defect list — each of these was checked against the code before
being recorded.

| Finding | Evidence | Why it is not fixed here |
| --- | --- | --- |
| `goods_receipts` / `goods_receipt_lines` written by `PurchaseOrders.tsx`, read by no page | grep: insert paths only | A goods-receipt history view is new UI, not an integration repair |
| `invoice_items` written by the quote→invoice conversion, never displayed | `Quotes.tsx:110` writes; no read | Needs an invoice detail surface; the server-side EBITDA reader is unaffected |
| `approval_actions` written by Approvals, never displayed | `Approvals.tsx:91,147` writes | The audit trail exists in the database and is not surfaced — a real gap, out of this mission's module set |
| `transactions` read by the Executive Cockpit, written by no page | `ExecutiveCockpit.tsx:126` | The cockpit's net-cash card already falls back to invoices/payments; writing a second ledger would repeat defect 6 |
| Three cash-ish tables (`cashflow`, `cashflow_entries`, `transactions`) | `cashflow_entries` now written by nothing | `business_cashflow` composes the real records; collapsing the legacy tables needs a data migration of its own |
| Calendar does not show task deadlines | `Calendar.tsx` reads `events` only | The composition is straightforward but it is a feature, and this session's mandate was integration repair |

---

## 8. Verification record

Environment: PostgreSQL 15.20 (container), chain applied from an empty database.

| Check | Result |
| --- | --- |
| Full chain **without** the closeout migration (`avenize_prefix`) | 469/469 applied clean |
| Full chain **with** the closeout migration (`avenize_full`) | **471/471 applied clean** |
| `45_module_integration_acceptance.sql` on the pre-fix database | **fails** — `column "project_id" does not exist` (exit 3) |
| `45_module_integration_acceptance.sql` on the fixed database | **13/13 journeys pass** |
| Closeout migration re-applied twice | idempotent (exit 0 both times) |
| Existing DB suites (04, 08, 09, 25, 27, 28, 32, 33, 34, 41, 42) | all pass — no regressions |
| `tsc -b --force` | 0 |
| `npx vitest run` | 1391/1391 (150 files) |
| `npm run build` | success |
| Contract manifest regeneration | byte-identical on re-run (1213 objects) |

The negative control matters more than the green run: the same suite that passes
on the fixed database fails immediately on the database built from the same
commit minus the fix. A journey test that cannot fail proves nothing.

### 8.1 A note on who guards a new SECURITY DEFINER function

`zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql` runs a dynamic
pass over `pg_proc` and prepends `PERFORM public.assert_business_access(...)`
to business-scoped functions that do not already carry a recognised guard. The
dumped definition on the full chain shows it applied to `business_cashflow` —
the composed body survived and gained a guard that **raises `42501`** for a
non-member instead of returning an empty set.

So the same function behaves differently depending on whether the closure has
run. J12 therefore accepts either outcome and asserts the invariant that matters:
**zero rows leak**. Asserting "returns 0 rows" as the only acceptable behaviour
would have made the suite pass locally and fail on the real chain — the exact
false confidence a journey test exists to prevent.
