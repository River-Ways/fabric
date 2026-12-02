# SUPPORT P1 — TICKETS LIFECYCLE BYPASS: CLOSURE

**Base:** `b483f62` (`feat/support-command-centre`, PR #859)
**Branch:** `fix/support-tickets-lifecycle-p1`
**Status:** implemented and executed on PostgreSQL 15.20. **Not merged, not deployed.**

## 1. Three defects, not one

**D1 — no lifecycle boundary on `tickets`.** `"Tickets update"` (008) is
membership-only with `USING` and no `WITH CHECK`, and the 998 blanket grant gives
`authenticated` table-level `UPDATE`. Any business member could set `status`,
`priority` or `assignee_id` directly, bypassing `support_case_transition` and
every SLA and approval rule behind it.

**D2 — a client could forge a terminal row.** `"Tickets create"` (008) allowed an
INSERT with any status the CHECK permits, including `resolved`, so the lifecycle
could be skipped from the other direction.

**D3 — `SelfAudit.tsx` has never created a ticket.** It inserted
`priority: 'normal'`; the CHECK is `low|medium|high|urgent`. Every attempt failed
with `23514`, and the error branch marked the finding `routed` locally and showed
"Finding routed (ticket table unavailable)" — a false success on a write that
never happened. That is why D1 and D2 were never noticed from the UI: the only
in-app writer was failing anyway.

## 2. What changed

`supabase/migrations/20261202190000_support_tickets_lifecycle_lockdown.sql`

- `REVOKE UPDATE ON public.tickets FROM PUBLIC, anon, authenticated`
- `GRANT UPDATE (satisfaction_rating) ON public.tickets TO authenticated`
- `"Tickets update"` keeps its `USING` and gains a matching `WITH CHECK`
- `"Tickets create"` requires `COALESCE(status,'open') IN ('open','in_progress')`

`satisfaction_rating` is the one column a client keeps: a post-resolution survey
answer, it cannot advance or reopen a case, and no RPC covers it.

`src/pages/SelfAudit.tsx`

- routed through `support_case_create(...)`
- priority mapped `critical|high → high`, otherwise `medium`
- the error branch reports "Could not route this finding to a case. Nothing was
  created." and does not mark the finding routed

No RLS predicate was weakened; no approval rule was touched.

## 3. Executed evidence

`tests/database/56_support_tickets_lifecycle.sql`, five assertions, run as
`authenticated` with `request.jwt.claims`, against a reproduced production grant
baseline (998 blanket on `tickets` and `ticket_replies`):

| # | Assertion | Result |
|---|---|---|
| 1 | direct `status` update refused | PASS (`insufficient_privilege`) |
| 2 | `satisfaction_rating` update persists | PASS |
| 3 | forged terminal insert refused | PASS |
| 4 | ordinary open insert succeeds | PASS |
| 5 | foreign business ticket invisible | PASS |

```
NOTICE:  56_support_tickets_lifecycle: ALL CHECKS PASSED
```

Negative control — restoring the broad grant:
`TEST FAIL: a client changed ticket status directly`. Restoring the lockdown:
`ALL CHECKS PASSED`. The suite measures the grant, not a fixture that lacks one.

## 4. Fixture trap worth recording

The first run failed with `permission denied` inside `set_first_response()`, a
BEFORE UPDATE trigger that `SELECT`s `ticket_replies`. Not a product defect: in
production the 998 blanket grants SELECT there, and the minimal chain did not.
The trigger is correctly non-definer. The fix was to reproduce the production
baseline in the harness, not to change the trigger. Changing product code to
satisfy a fixture would have hidden real behaviour.

## 5. Not run — stated, not implied

| Item | Status | Why |
|---|---|---|
| PostgreSQL 17 | NOT RUN | only 15.20 provisioned this session |
| Full 469-migration chain | NOT RUN | targeted chain used; `20261202140000` not applied in the harness |
| `support_case_create` / `support_case_transition` execution | NOT RUN | need the full support schema; verified statically (both `SECURITY DEFINER`, `search_path = public`) |
| Concurrency | NOT RUN | |
| Authenticated browser smoke test | NOT RUN | no browser runtime |

## 6. Verdict

**P1 partially closed — grant and RLS layer proven, RPC and browser layers
unverified.** §5 defines what remains before this merges.

## 7. Unit suite — one pre-existing failure, not caused by this change

`npx vitest run`: **1399 passed, 1 failed (1400)**.

The failure is `tests/frontend/lib/convergenceGuards.test.ts > the verifier
negative suite passes (fail-closed on absent/lies/network)`. Verified **pre-existing**:
with this change stashed, the same file fails the same way at base `b483f62`
(1 failed / 13 passed). It is unrelated to tickets — it exercises the contract
verifier's negative cases.

Recorded rather than fixed: it belongs to the convergence workstream, not the
support P1, and fixing it here would mix two review scopes.

---

## 8. Forged lifecycle timestamps — the status restriction did NOT cover them

**The question was right, and the answer was bad.** At `13874df` an authenticated
user could insert a ticket with `status='open'` and `resolved_at = now()`,
`first_response_at = now()` already set. Measured:

```
insert into tickets (…, status, priority, resolved_at, first_response_at)
  values (…, 'open', 'high', now(), now());
→ (1 row)
select status, resolved_at is not null, first_response_at is not null
→ open | t | t
```

`has_column_privilege('authenticated','tickets','resolved_at','INSERT')` was
`true`. The `open/in_progress` restriction constrains one column; it says nothing
about the other thirteen. A forged `resolved_at` corrupts first-response time,
resolution time and every SLA metric derived from them, while the row still looks
like a legitimate open case.

**Fix — the same shape as the UPDATE grant.** `REVOKE INSERT` on the table, then
`GRANT INSERT (id, business_id, subject, description, status, priority, category,
source, customer_name, customer_email, customer_id, assignee_id)`. A client
statement that names `resolved_at` or `first_response_at` is now rejected at the
privilege layer, before RLS is consulted, and the column list is the boundary
rather than a list of forbidden values.

After: `has_table_privilege(…,'INSERT') = false`,
`has_column_privilege(…,'resolved_at','INSERT') = false`.

**Two assertions added to the suite** (now seven):

| # | Assertion | Result |
|---|---|---|
| 6 | insert with forged `resolved_at` refused | PASS (`insufficient_privilege`) |
| 7 | insert with forged `first_response_at` refused | PASS (`insufficient_privilege`) |

```
NOTICE:  56_support_tickets_lifecycle: ALL CHECKS PASSED
```

**Negative control** — restoring table-level `INSERT` (leaving the UPDATE lockdown
in place, so the failure cannot be attributed to it):

```
TEST FAIL: a client forged resolved_at on insert
```

restoring the lockdown: `ALL CHECKS PASSED`.

## 9. Verdict at this head

Privilege layer: **closed** for UPDATE (lifecycle columns) and INSERT (all
lifecycle and derived-timestamp columns), with negative controls for both.

Still open, unchanged from §5: RPC execution, PostgreSQL 17, full chain,
concurrency, browser smoke. The P1 is **not** closed and this branch is **not**
ready to merge.
