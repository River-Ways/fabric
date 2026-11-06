# Ever Gauzy → Avenize: engineering closeout

Branch `fix/rpc-authorization-gate-and-writer-closure` · PR #601 · 3 commits

Ever Gauzy (`ever-co/ever-gauzy`) is AGPL-3.0. It was studied for concepts only.
No Gauzy source, dependency or visual pattern was copied into Avenize.

---

## 1. What was investigated in Gauzy

Read at source level, not from the README:

| Area | Gauzy artefact | What it established |
|---|---|---|
| Timesheet model | `packages/core/src/lib/time-tracking/timesheet/timesheet.entity.ts` | `isBilled`, `lockedAt`, `isEdited`/`editedAt` — an approved period is a frozen artefact, and billing is recorded on it |
| Approval policies | `packages/core/src/lib/approval-policy/approval-policy.entity.ts` | A per-organization/tenant catalog of approval **types** (`name`, `description`, `approvalType`) — a taxonomy, not a routing rule. Checked because the first draft of this table claimed it routed approvals by amount and scope; the entity has no amount or scope field, so that claim was wrong and is corrected here. Avenize already routes by amount via `business_approval_config` + `is_approval_required` (auto-approve-below floor, per-category overrides, sole-proprietor bypass), so this is **no gap** — Gauzy is the simpler of the two here. |
| Employee extensibility | `packages/core/src/lib/employee-setting/employee-setting.entity.ts` | Per-employee typed key/value settings (`employeeId` + setting name/value), scoped by the tenant/organization base entity. Studied only; Avenize has no equivalent and none of the timesheet defects needed one. |
| Multi-tenancy | `Tenant`, `Organization` entities | Tenant → organization → employee hierarchy |
| Team leads | `packages/core/src/lib/organization-team-employee/organization-team-employee.entity.ts` | A team-level `isManager` flag on the team-employee join, plus `OrganizationTeam` membership. Verified while correcting this table: the first draft said "employee manager relations / recursive reporting traversal", which overstated it — the join carries a manager *flag*, not a manager *relation*, so there is no recursive manager hierarchy to traverse. Avenize models reporting directly instead (`staff.manager_id` + `get_direct_reports()`), i.e. the more capable of the two. **No gap.** |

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

| D9 | **Five more anon-reachable writers**, invisible until D1's fix was completed. The scanner keyed definitions by BARE NAME, so only the last overload of a name was audited, and `UNVERIFIED` did not block — so with a supplied-but-unreachable DB URL every finding went advisory and the gate still printed "no blocking". `psycopg2` was missing, which is what made it unreachable. | Gate after installing the driver: **5 blocking, exit 1** — `bootstrap_business` (creates a business + owner + staff row from caller-supplied `password_hash`), `rsvp_event`, `award_xp_with_streak`, `update_user_engagement`, `record_decision_learning` |
| D8 | **#601's own closure file broke a fail-closed boundary #594 had just established.** Its trailing `GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO service_role` re-granted `platform_ops()` / `riverways_platform_analytics()`, whose `is_platform_admin()` / `is_riverways_admin()` guards need a JWT and can therefore never authorize `service_role`. The file sorts after every other `zzz` migration, so the blanket silently won. | Suite 39 on the merged tree: `service_role must not hold EXECUTE on platform_ops()` — **green on both branches alone** |
| D8b | **The first fix for D8 was itself a defect.** It replaced the blanket grant with an assertion that `service_role` holds no EXECUTE on those two functions. On this branch that migration does not exist, so the branch never revoked the grant and the assertion failed its own apply: `Applied 471/472`. | `check_migration_apply.py` on the branch DB after the first fix |

D7 is listed deliberately. It was found by the fresh-chain gate, not by review.
D8 and D9 are listed for the same reason: D8 was found by the **merge**, and D9
by completing a fix rather than by looking for it. None of the three came from
reading code.

D9's five functions were each checked for a legitimate unauthenticated caller
**before** being revoked — three are called from the app by a signed-in user
(`GamificationContext`, `eventTracker`, `DecisionReviewCard`), two have no caller
anywhere in `src/` or `supabase/functions/`. The closure re-grants the three to
`authenticated` and the suite asserts that, so closing the exposure cannot have
closed a working path.

**Recorded, not silently accepted (D10).** `award_xp_with_streak` and
`update_user_engagement` take `p_user_id` from the caller, so a signed-in user
can pass another user's id and write their XP or engagement record. Not
reachable from the UI (both callers pass their own id), but it is a real
cross-user write. Closing it means redeclaring the atomic XP/streak/level logic,
which should not happen inside a pre-ads freeze without the owner of that
function reviewing it. The P0 — anon access — is closed; this is logged.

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
supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzzz_anon_writer_closure.sql   (D9)
supabase/migrations/zzzzzzzzzzzzzzzzzzzzzzzzzz_anon_reachable_writer_closure.sql (D8, amended)
tests/database/45_timesheet_submit_authorization.sql                      (D3)
tests/database/46_timesheet_approval_lock.sql                             (D4)
tests/database/47_output_column_shadow.sql                                (D5, D7)
tests/database/48_timesheet_lock_closure.sql                              (F1, F2)
tests/database/49_anon_writer_closure.sql                                 (D9)
scripts/verify-local-ci.sh                                                (wire suites 48/49; driver check)
supabase/contract/production_contract.json                                (regenerated)
```

PR #601, three commits. No new runtime dependency. No Gauzy code.

## 6. Security improvements and test results

Branch alone (`fix/rpc-authorization-gate-and-writer-closure`):

| Gate | Result |
|---|---|
| Migrations, fresh `postgres:15` | **472/472 clean** |
| `verify-local-ci.sh --all` | **64 PASS / 0 FAIL / 0 BLOCKED**, exit 0 |
| TypeScript | 0 |
| DB/RLS/security suites | 45, 46, 47, 48, 49 + the RLS/tenant/offboard set — **all pass** |
| `rpc authorization` | 0 blocking, exit 0 (was 5 blocking) |

Merged #594+#601 tree — the tree that would ship (§11 has the full table):
**500/500 migrations**, **31 PASS / 0 FAIL / 0 BLOCKED** local CI,
**66 DB suites passed / 0 failed**, **1659/1659** unit tests, clean build,
`rpc authorization` 0 blocking.

Governance on this branch: **RELEASE APPROVED**, P0=0. The `ux gate` initially
failed on the merged tree and was **environmental, not a code signal** — WebKit's
OS libraries were missing after the container reset, so all 42 Mobile Safari
specs failed in 2ms with `Host system is missing dependencies to run browsers`
while chromium passed. After `playwright install-deps webkit` the WebKit project
passes (42 passed / 34 skipped) and the gate goes green. Recorded because "the
UX gate failed" would otherwise read as a regression.

The local route itself was repaired while doing this. It reported
`rpc authorization — 87 blocking` when `psycopg2` was absent: the gate is
correct (it fails closed, and an `UNVERIFIED` finding is *meant* to block), but
the route could not tell "one prerequisite is missing" from "87 security
failures". It now checks for the driver and reports BLOCKED with the install
command, the same way it already handles deno. CI installs `psycopg2-binary`
(`schema-drift.yml`); only the local route could mislead this way.

`edge functions` **PASS** (21 passed / 0 failed) with deno 2.9.8 — installed
into the gitignored `.artifacts/deno/bin`, which `verify-local-ci.sh` already
auto-detects. An earlier run of this session reported it BLOCKED; that was
deno being absent, not the functions failing. The distinction matters because
`blocked` is not `pass`, and the gate is written to keep them apart.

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
| Owner/Admin | 23 unauthenticated write paths closed (the 23 from D2, with D9's five closed as the gate was completed). The authorization gate keys by full signature, so every overload is evaluated — it previously saw 312 of the database's 547 `SECURITY DEFINER` functions, because it read only the function header and audited one overload per name. |
| Platform | The gate that failed to see this class now sees it, and a second gate covers the shadow class. The local route no longer reports a missing driver as 87 security failures. |

## 9. Deferred until after ads certification

- **`is_billed` has no consumer yet.** Payroll does not read timesheets
  (`grep` over the payroll migrations shows no read). The guard exists before
  the consumer, which is the correct order.
- **Gauzy `ApprovalPolicy`** — NOT deferred, because there is nothing to defer.
  Checked at source (§1): the entity is a per-tenant catalog of approval
  *types* (`name`, `description`, `approvalType`) with no amount or scope field.
  Avenize already routes by amount via `business_approval_config` +
  `is_approval_required` (auto-approve-below floor, per-category overrides,
  sole-proprietor bypass), so Avenize is the more capable of the two. Listed
  here rather than dropped so the earlier incorrect claim cannot resurface.
- **Gauzy `EmployeeSetting`** — typed key/value per tenant instead of flat
  columns. Studied; genuinely absent from Avenize, but no defect found this
  session needed it, so it is deferred on value rather than on risk.
- **Removal of the deprecated `intelligence_*` trio** — stamped DEPRECATED by
  migration 085 in favour of the 063 family. Repaired rather than deleted
  because the standing intent is one further release of callability.
- **The `authenticated` member acting cross-tenant class** — separate from the
  anon-reachability closed here, and not claimed as fixed.
- **93 advisory findings** from the authorization gate: writers that require a
  session and hold no in-body authorization expression. Listed for review, not
  silently accepted. The count is advisory-only; the gate reports **0 blocking**
  on both this branch and the merged tree.

## 10. Remaining blockers requiring external action

1. **Live database apply.** Verified on a fresh `postgres:15` —
   **472/472 on this branch** and **500/500 on the #594+#601 combined tree** —
   but production convergence still needs `SUPABASE_DB_URL`. Until then the live
   database does not carry these repairs.
2. **Edge function deployment** — 11 of 12 functions and the provider secrets
   (`PAYSTACK_SECRET_KEY`, `RESEND_API_KEY` + `EMAIL_FROM`,
   `RESEND_WEBHOOK_SECRET`, `APP_URL`, `VITE_META_PIXEL_ID`).
3. **Cloudflare managed challenge** — `cf-mitigated: challenge` on the app hosts
   blocks unauthenticated browser verification of production.
4. **GitHub Actions runner allocation** — account-level; every job fails before
   runner allocation, so CI cannot produce evidence. Local CI is the substitute.

## 11. Deployment readiness and paid-ads certification

**Deployment readiness: ready to merge.** Re-verified below on the merged
#594+#601 tree, which is the tree that would ship.

| Gate | Result |
|---|---|
| Migrations, fresh `postgres:15` | **500/500 applied cleanly** (472/472 on this branch alone) |
| `scripts/verify-local-ci.sh --all` | **31 PASS / 0 FAIL / 0 BLOCKED**, exit 0 (64 PASS on this branch) |
| DB/RLS/security suites | **66 passed / 0 failed / 4 skipped** |
| `npx tsc -b --noEmit` | 0 errors |
| `vitest run` | **1659/1659** (189 files) |
| `vite build` | clean |
| RPC authorization gate | **96 findings, 0 blocking**, exit 0 |
| Negative-tested suites | 48 (lock closure), 49 (anon closure) — both fail when reverted |

The #594+#601 pair diverged, so this section reports the **merged** tree rather
than either branch. The merge exercised one defect that neither branch could
show alone — see §3 D8.

**D8 — the merge itself found a defect neither branch could.** #601's
`zzzzzzzzzzzzzzzzzzzzzzzzzz_anon_reachable_writer_closure.sql` ended with
`GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO service_role`. That grant
was gratuitous (every revoke in the file names `FROM PUBLIC, anon`; nothing
touches `service_role`, and 998's blanket grant names `authenticated` only), and
it **broke a fail-closed boundary #594 had just established**: `platform_ops()`
and `riverways_platform_analytics()` authorize through `is_platform_admin()` /
`is_riverways_admin()`, which need a JWT, so a `service_role` caller can only
ever reach the unauthorized branch. #594's suite 39 asserts `service_role` does
NOT hold EXECUTE on either; the closure file sorts after every other `zzz`
migration, so the blanket silently won. Observed as
`service_role must not hold EXECUTE on platform_ops()` on the merged tree —
**green on both branches individually**.

The fix is the **removal** of the grant. Every revoke in that file names
`FROM PUBLIC, anon`; nothing in it touches `service_role`, and 998's blanket
grant names `authenticated` only, so `service_role`'s EXECUTE survived the file
untouched. The re-grant protected nothing and only widened the surface. Not
granting is the whole fix.

**D8b — the first attempt at D8 was itself a defect, and only the branch DB
caught it.** The first fix replaced the blanket with an assertion that
`service_role` holds no EXECUTE on those two functions. That invariant belongs
to the migration which *defines* them (#594's `20261020120000`), and this branch
does not contain it — so the branch never revoked the grant, and the assertion
failed its own apply with `Applied 471/472`. A guard is only meaningful in the
file that owns the thing it guards; asserting the absence of a revoke this file
never performs is a false negative on any chain without that migration. Removed
it, kept the self-contained `anon` assertion (that one is about a revoke this
file *does* perform), and re-verified: **472/472** on the branch.

That sequence is the concrete value of the #594-vs-#601 reconciliation: the
merge found a defect neither branch could show, and the branch DB then caught a
bad fix for it.

**Paid-ads certification: NOT certified.** Certification is not a property of
this branch. It requires the live apply, the edge deploys and the production
verification gates to run against production — all four items in §10. Those are
credential- and account-gated and cannot be closed from the repository.

**PR status:** #601 (this work) and #594 (pre-ads certification candidate) are
both open, both draft, both reported mergeable by the GitHub API. The merge was
rehearsed and verified here but **not pushed to either branch** — reconciling the
two is an owner decision (which branch becomes the certification candidate),
and pushing to #594's branch would rewrite another session's candidate without
authority. #601 head: `20c2af2`. CI cannot weigh in: it still allocates no
runner (§10 item 4), so every check on both PRs is empty rather than red.

No gate was weakened, no certification definition was changed, and no unverified
migration was deployed to obtain a PASS.
