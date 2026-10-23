# Ever Gauzy → Avenize: engineering closeout

Branch `fix/rpc-authorization-gate-and-writer-closure` · PR #601 · 3 commits

Ever Gauzy (`ever-co/ever-gauzy`) is AGPL-3.0. It was studied for concepts only.
No Gauzy source, dependency or visual pattern was copied into Avenize.

---

## 1. What was investigated in Gauzy

Read at source level, not from the README:

| Area | Gauzy artefact | What it established |
|---|---|---|
| Timesheet model | `packages/core/src/lib/timesheet/*.entity.ts` | `isBilled`, `lockedAt`, `isEdited`/`editedAt` — an approved period is a frozen artefact, and billing is recorded on it |
| Approval routing | `packages/core/src/lib/approval-policy/approval-policy.entity.ts` | Approvals routed by amount and scope rather than a single approver |
| Employee extensibility | `EmployeeSetting` (typed key/value) | Per-tenant custom fields without schema churn |
| Multi-tenancy | `Tenant`, `Organization` entities | Tenant → organization → employee hierarchy |
| Org chart | employee manager relations | Recursive reporting traversal |

The timesheet model is the finding that produced a defect fix. The others are
recorded as studied and deferred, not silently dropped.

## 2. Already present in Avenize (verified, not assumed)

`businesses`, `organizations`, `staff`, `reporting_structure`, `contacts`,
`leads`, `lead_requests`, `deals`, `quotes`, `sales_orders`, `invoices`,
`payments`, `payment_transactions`, `payment_refunds`, `expenses`,
`expense_claims`, `budgets`, `accounts`, `account_balances`, `projects`,
`tasks`, `milestones`, `time_entries`, `timesheets`, `payroll_runs`,
`attendance_records`, `leave_requests`, `approvals`, `approval_actions`,
`automations`, `automation_runs`, `notifications`, `purchase_requests`, `rfqs`,
`purchase_orders`, `vendors`, `inventory`, `products`, `assets`, `kpi_metrics`,
`business_health_scores`, `key_results`, `business_risks`, `claims` (the
recommendation/outcome loop), `business_events`, `usage_events`,
`self_audit_findings`, `knowledge_*`, plus RLS on 378 tables and the two-flag
module gate.

Avenize's business-entity coverage is genuinely broad. The defects below were
not missing capability — they were **capability that was wired up and did not
run**.

## 3. Actual gaps and defects found

Each was reproduced against a real database before being called a defect.

| # | Defect | Measured evidence |
|---|---|---|
| D1 | `check_rpc_authorization.py` read only the function header for `SECURITY DEFINER`, so the trailing form was classified `SECURITY INVOKER` and skipped. **312 of 547** functions were audited; the gate reported `0 blocking`. | Gate output before/after: 0 → 25 findings |
| D2 | **23 `SECURITY DEFINER` writers reachable by an unauthenticated caller** | `SET ROLE anon` → `send_notification(<any user_id>, 'phish', ...)` returned an id. `update_account_balances` (GL postings) and `advance_migration` (cross-tenant) likewise |
| D3 | `submit_timesheet` raised `42702` on every call (the `RETURNS TABLE` output column shadowed the table column), rolling back the totals recompute, the approvals row **and** the status change. Submitter id taken from the caller unchecked. | Reproduced on the full chain |
| D4 | **An approved timesheet's basis could be inflated 40×, silently.** The entry trigger had no status check and `recompute_timesheet_totals` summed every entry regardless of status. No `is_billed`. | `120` → `UPDATE time_entries SET manual_minutes = 4800` → `4800`, no re-approval |
| D4b | `submitWeek` upserted `status: 'draft'` on `onConflict (staff_id, week_start)`, so re-submitting an approved week overwrote the approval. A direct `UPDATE timesheets.status` did the same. | Code + absence of any guard trigger |
| D5 | **8 functions dead on every call** (`42702`), 6 of them anon-reachable. Includes `get_time_entries_range` (time tracking) and `said_vs_used` + `record_recommendation_outcome` (both called from `businessOS.ts`) | Dynamic probe: **9 of 108** `RETURNS TABLE` functions dead |
| D6 | `intelligence_risk_anomalies` compared `p.created_at - p.created_at` — always `0`, therefore always `< 24 hours`, so every refund matched and the refund's own timestamp was never consulted | Read from the body; column is `requested_at` |
| D7 | **The first fix shipped `42804`**: `COUNT()` (bigint) into an `INTEGER` output column. The gate was green because it only proved name resolution. | Gate reported `3c. intelligence_capacity does not execute` after strengthening |

D7 is listed deliberately. It was found by the fresh-chain gate, not by review.

## 4. Implemented and repaired

**Authorization.** `FUNC_RE` captures the trailing `SECURITY DEFINER`. The
closure revokes `EXECUTE` from `PUBLIC` and `anon` on the 23 writers and the 6
anon-reachable readers, re-asserted in a late-sorting file because
`998_create_all_missing_tables.sql` grants `EXECUTE` on every function and sorts
earlier.

A guard using the repository's own `is_business_member` was rejected. Read from
its definition, it returns TRUE when `request.jwt.claims` has no `sub` — correct
for a trigger or cron job, and a no-op for `anon`, which also has no `sub`. The
readers instead use the established pattern: a session with no `auth.uid()` is
trusted; otherwise the caller must be a member.

**Timesheets.** Additive columns `locked_at`, `is_billed`, `billed_at`,
`edit_count`, `last_edited_at`; existing approved rows backfilled as locked.
`timesheet_is_locked()` is the single predicate. The entry-change trigger
refuses a write against a locked timesheet, so the write does not land either.
`recompute_timesheet_totals` keeps the same refusal, so a direct RPC call cannot
bypass the trigger. `mark_timesheet_billed()` is approved-only, role-gated and
idempotent. `enforce_timesheet_status_authorization` requires owner/admin/manager
to move a timesheet into or out of `approved`.

Nothing legitimate is refused — entries stay editable while a timesheet is
`draft`, `reopened` or `submitted`, which is the whole editing window.

**Functions.** The 8 shadowed references are qualified; the `42804` cast added;
the always-true refund predicate corrected.

**Frontend.** `submitWeek` refuses an approved week. Approve/Reject were
rendered for every role while `decide_timesheet` requires owner/admin/manager —
a staff member was shown an action the server would refuse. Now gated, with the
waiting state shown. Locked and billed states are visible with the remedy named.

## 5. Files, migrations and PRs

```
scripts/check_rpc_authorization.py                                        (D1, D2)
src/pages/TimeTracking.tsx                                                (D4b, UX)
supabase/migrations/20261023090000_timesheet_submit_guard_and_repair.sql  (D3)
supabase/migrations/20261023100000_timesheet_approval_lock_and_billing.sql (D4)
supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_anon_reachable_writer_closure.sql (D2)
supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_output_column_shadow_closure.sql  (D5, D6)
tests/database/45_timesheet_submit_authorization.sql                      (D3)
tests/database/46_timesheet_approval_lock.sql                             (D4)
tests/database/47_output_column_shadow.sql                                (D5, D7)
scripts/verify-local-ci.sh                                                (wire 3 suites)
supabase/contract/production_contract.json                                (regenerated)
```

PR #601, three commits. No new runtime dependency. No Gauzy code.

## 6. Security improvements and test results

| Gate | Result |
|---|---|
| Migrations, fresh `postgres:15` | **470/470 clean** |
| Local CI (`verify-local-ci.sh --with-db`) | **59 PASS / 0 FAIL** |
| TypeScript | 0 |
| vitest | **1372/1372** (147 files) |
| Governance | **RELEASE APPROVED**, COMPLIANCE 91.7%, P0=0 |
| `rpc authorization` | 0 blocking |
| Design constitution | PASS |
| Pricing constitution | HOLDS |

`edge functions` reports UNKNOWN locally because deno is not installed here; CI
installs it via `denoland/setup-deno@v2`.

Each new suite is **negative-tested** — the defect is reintroduced and the suite
must fail:

- `45` — restoring the buggy body fails with the exact production `42702`;
  re-granting `anon` fails assertions 8 and 9.
- `46` — restoring the unguarded recompute fails 4–6 with the exact
  `120 → 4800` drift, plus 2, 7 and 12b.
- `47` — reverting `get_time_entries_range` fails 1 and 3; the pre-fix
  `intelligence_capacity` fails 3c.

Two probe bugs were caught by negative controls rather than by review, and are
worth carrying forward:

1. The first shadow probe passed `nullif(repeat('x',1),null)` — the text `'x'`,
   not NULL — so every candidate failed argument resolution with `42883` and it
   reported a vacuous **"0 findings"**. Arguments must be cast to their
   *declared* type.
2. `45`'s first draft **passed against the buggy function** because a previous
   run had left the timesheet submitted. A journey test that reuses leftover
   rows cannot detect the defect it exists for.

## 7. Cross-module workflows

This session closed **defects**; it did not construct new workflows. Stated
plainly because the distinction matters:

- **Now working as a result:** employee time entry → weekly submission →
  manager approval → frozen basis. Previously `submit_timesheet` rolled back on
  every call and the basis could be edited afterwards.
- **Now working as a result:** the recommendation outcome loop
  (`record_recommendation_outcome`) and the said-vs-used gap report
  (`said_vs_used`) — both frontend-called, both previously dead.
- **Verified as already working, not modified:** quote → order → invoice →
  payment, PR → PO → receipt → inventory, leave request → approval.
- **Not built:** the full Lead → … → Accounting and Recruitment → … → Payroll
  chains. The payroll consumer of timesheets does not exist yet (see §9).

## 8. Functional improvement by role

| Role | Effect |
|---|---|
| Employee | Can actually submit a week. Cannot silently reset their own approved timesheet. Sees the waiting state instead of an action that would be refused. |
| Manager | Approval is meaningful — the basis is frozen and the edit history is recorded. Approve/Reject gating now matches the server. |
| Owner/Admin | 23 unauthenticated write paths closed. The authorization gate audits 100% of `SECURITY DEFINER` functions instead of 57%. |
| Platform | The gate that failed to see this class now sees it, and a second gate covers the shadow class. |

## 9. Deferred until after ads certification

- **`is_billed` has no consumer yet.** Payroll does not read timesheets
  (`grep` over the payroll migrations shows no read). The guard exists before
  the consumer, which is the correct order.
- **Gauzy `ApprovalPolicy`** — route approvals by amount and scope rather than a
  single manager.
- **Gauzy `EmployeeSetting`** — typed key/value per tenant instead of flat
  columns.
- **Removal of the deprecated `intelligence_*` trio** — stamped DEPRECATED by
  migration 085 in favour of the 063 family. Repaired rather than deleted
  because the standing intent is one further release of callability.
- **The `authenticated` member acting cross-tenant class** — separate from the
  anon-reachability closed here, and not claimed as fixed.
- **~50 advisory findings** from the authorization gate: writers that require a
  session and hold no in-body authorization expression. Listed for review, not
  silently accepted.

## 10. Remaining blockers requiring external action

1. **Live database apply.** The migrations are verified on a fresh
   `postgres:15` (470/470) but production convergence still needs
   `SUPABASE_DB_URL`. Until then the live database does not carry these repairs.
2. **Edge function deployment** — 11 of 12 functions and the provider secrets
   (`PAYSTACK_SECRET_KEY`, `RESEND_API_KEY` + `EMAIL_FROM`,
   `RESEND_WEBHOOK_SECRET`, `APP_URL`, `VITE_META_PIXEL_ID`).
3. **Cloudflare managed challenge** — `cf-mitigated: challenge` on the app hosts
   blocks unauthenticated browser verification of production.
4. **GitHub Actions runner allocation** — account-level; every job fails before
   runner allocation, so CI cannot produce evidence. Local CI is the substitute.

## 11. Deployment readiness and paid-ads certification

**Deployment readiness: ready to merge.** 470/470 migrations on a fresh chain,
59/59 local gates, 1372 unit tests, governance RELEASE APPROVED with P0=0, and
three negative-tested regression suites.

**Paid-ads certification: NOT certified.** Certification is not a property of
this branch. It requires the live apply, the edge deploys and the production
verification gates to run against production — all four items in §10. Those are
credential- and account-gated and cannot be closed from the repository.

No gate was weakened, no certification definition was changed, and no unverified
migration was deployed to obtain a PASS.
