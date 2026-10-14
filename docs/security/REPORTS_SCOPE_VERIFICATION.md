# Reports Scope Verification — Issue #480 (P0-1, P0-2)

Evidence-backed status for the Reports access-control and financial-correctness
gaps. Each row states what was actually inspected or executed, not a
certification. Verified against the local migrated database
(`supabase/migrations` applied to PostgreSQL 17) and the frontend test suite.

- Repository: `akinsify00511-cpu/fabric`
- Branch: `openhands/reports-scope-verify` (base `origin/feat/all-user-experience-coverage` @ `eb7f60ae`)
- Local CI: `scripts/verify-local-ci.sh --with-db` → PASS, every executed gate
  passed (`.artifacts/local-ci-final2`). An earlier run without `deno` on PATH
  reported the `edge functions` gate as BLOCKED; installing `deno` locally
  (`npm i deno`, then `PATH=node_modules/.bin:$PATH`) cleared it and the gate
  passed.
- Evidence directory: `.artifacts/local-ci-final2`

## Payment total integrity (no double-count)

The new "Payments received in period" figure is a plain `SELECT amount FROM
payments WHERE business_id = <active> AND invoice_id IS NOT NULL AND date BETWEEN
<from> AND <to>` with no join and no aggregation across tables. Reviewed against
the three failure modes named in the closeout instructions:

- Cannot double-count: one row per payment; no join, so no fan-out.
- Cannot include another business: filtered by the server-derived
  `staff.business_id`.
- Cannot misrepresent unrelated payments as invoice payments: `invoice_id IS NOT
  NULL` excludes non-invoice ledger entries.

Refunds are not netted out; the on-screen caption states this explicitly. Netting
refunds belongs with the `paid_at` lifecycle work below so it lands once, with its
own tests.

## P0-3 — Tenant isolation and sensitive records

Systematic check: enumerate every `public` table with a `business_id` column and
assert RLS is enabled. Result on the migrated schema: 383 of 385 business-scoped
tables had RLS; **2 did not** — `recognition` and `business_health_scores`, both
granting SELECT/INSERT/UPDATE/DELETE to `authenticated` with no policy, so any
authenticated user could read and write every business's rows.

Root cause: `072_rls_backfill_cross_tenant_tables.sql` guards each block with
`EXCEPTION WHEN undefined_table` and carries a `0`-prefixed numeric name, so it
sorts **before** the timestamp-named migrations that create its targets.
`recognition` is created by `20240101000001_automation_webhook_tables.sql`, so the
guarded block silently skipped and the table was later created with no RLS.
`business_health_scores` (created by `093_business_health_engine.sql`) was never
covered at all.

| Item | Evidence | Status |
| --- | --- | --- |
| `recognition` (read by `CompanyWall.tsx`) | RLS enabled + business read/write policies, business-scoped via `get_current_staff()`. | fixed and tested |
| `business_health_scores` | RLS enabled + business-scoped SELECT policy. Written only by SECURITY DEFINER engine functions, so no client write policy (least privilege). | fixed and tested |
| Invariant guard | New migration fails loudly (`RAISE EXCEPTION`) if any business-scoped table lacks RLS; duplicate check added as TEST GROUP 0 in `04_rls_attack_suite.sql`. | fixed and tested |

Negative control: on the pre-fix schema the suite exits 3 with
`TEST FAIL: business-scoped tables without RLS: business_health_scores,
recognition`; after the migration it prints `TEST GROUP 0 PASS` and exits 0. The
full chain applies cleanly (444/444) with the invariant satisfied on a fresh
database.

Not yet verified: tables whose tenancy is expressed only through a parent FK (no
`business_id` column) are outside this check — e.g. `payroll_items` is covered by
`072`, but the invariant cannot see such tables. Live cross-tenant probes through
RPCs, edge functions, exports and background jobs are still unverified.

## P0-6 — Payment and subscription lifecycle (source review)

Read `supabase/functions/paystack-webhook/index.ts` end to end. Verified by
inspection:

| Control | Evidence | Status |
| --- | --- | --- |
| Signature verification | HMAC check on the raw body before any parse; rejects with 401. | verified working |
| Event idempotency | `payment_webhook_events` insert keyed on `provider:event_id`, unique-constrained; duplicate insert short-circuits. | verified working |
| Replay safety | Ledger claim is a compare-and-swap (`.eq('status','pending')`), so a second delivery cannot double-credit. | verified working |
| Amount/currency match | Compares provider `requested_amount`/`amount`/`currency` against the stored ledger row; mismatch → failed, no credit. | verified working |
| Invoice settlement | Recomputes `amount_paid` + `balance` from stored total; sets `paid`/`partially_paid`. | verified working |
| Canonical ledger | Inserts into `payments` with `idempotency_key = paystack:<reference>` and tolerates unique-violation (23505). | verified working |
| Subscription entitlement | Upserts `business_subscriptions` on `business_id`; records `subscription_payments` guarded on `provider_payment_id`. | verified working |

Not verified: a controlled real-payment end-to-end proof. It needs an E2E test
account or `SUPABASE_SERVICE_ROLE_KEY` and is deliberately last.

## P0-4 / P0-5 — Not yet verified in this pass

- **P0-4 Authentication and membership lifecycle** — not investigated beyond the
  existing `session lifecycle` and `session-lifecycle` gates, which pass. Sign-in,
  invitation acceptance, company switching, role change, session revocation and
  offboarding still need an authenticated journey walk.
- **P0-5 Production and migration truth** — the deployed commit, applied
  migrations, deployed Worker build and scheduled jobs were not confirmed from
  this workspace. Local chain applies 444/444 cleanly; production is separate.

## P0-1 — Reports access control

| Layer | Evidence | Status |
| --- | --- | --- |
| Route gate | `src/App.tsx` renders `mg('reports', <Reports/>)`; `RequireModule` gates on the server RPC `can_access_module(business_id, 'reports')`. | verified working |
| Nav gate | `src/components/Shell.tsx` filters nav via `useAccessibleModules()` (same server RPC); `/app/reports` maps to tool key `reports`. | verified working |
| Business scope | `src/pages/Reports.tsx` scopes every query by `staff.business_id` (the active membership from `get_current_membership()`), not by a client-supplied id. | verified working |
| Database RLS | `tests/database/04_rls_attack_suite.sql` proves cross-tenant read/write denial for `deals`, `contacts`, `invoices` — extended in this change to also cover `tasks` and `payments`, the two other tables the Reports page aggregates by `business_id`. | fixed and tested |
| Metric governance | `metric_definitions` + `calculate_business_metrics` (migration `086_metric_registry_and_engine.sql`) is the canonical governed engine; Reports uses plain business-scoped aggregates. | partial (see P1-19) |

Negative control: with `ALTER TABLE public.tasks DISABLE ROW LEVEL SECURITY`
applied, the new assertion fails —
`FAIL - Owner A cannot read Business B tasks (expected {0}, got {1})` — then
passes again once RLS is re-enabled. The test is not vacuous.

Not yet verified (needs a live/staging Supabase): authenticated live journey
per role (employee / team_lead) confirming the RPC grants/denies as the matrix
intends, and export/drill-down paths that bypass `Reports.tsx`.

## P0-2 — Invoice and payment timing

| Item | Evidence | Status |
| --- | --- | --- |
| Canonical ledger | `payments` table carries the business-scoped payment ledger with an authoritative `date` column (verified via `\d public.payments` on the migrated database). | verified working |
| Server-derived invoice totals | `create_invoice` / `record_invoice_payment` (migration `20260818140000`, hardened by `20260914172208`, `20261003000003`) recompute `amount_paid` + `balance` server-side from the stored total; the client never supplies `balance`. | verified working |
| Payment idempotency | `record_invoice_payment` dedupes on `(business_id, invoice_id, reference)` and rejects `PAYMENT_REFERENCE_CONFLICT`. | verified working |
| Period payment metric | `Reports.tsx` previously had no payment-date figure. Added "Payments received in period" sourced from invoice-linked `payments` records filtered by `payments.date` — the canonical payment date — instead of relying on invoice `updated_at`. | fixed and tested |
| Invoice "paid in period" | Still uses invoice `updated_at` as a proxy; the `invoices` table has no dedicated `paid_at`. The UI now states this explicitly rather than implying a true payment date. | partial (blocked on schema) |

Remaining dependency for the partial row: a server-maintained `invoices.paid_at`
(or deriving the figure from the `payments` ledger) so "invoices marked paid in
period" matches the canonical payment date. That is a schema change and should
land with its own migration and regression test.

## Tests executed

- `tests/frontend/pages/reportsPeriodMetrics.test.ts` — 5 passed (4 pre-existing
  + 1 new canonical-payment-metric assertion). Negative control against the
  pre-fix source: the new assertion fails.
- `tests/database/04_rls_attack_suite.sql` — passes with the two new cross-tenant
  assertions; negative control fails as shown above.
- Full gate suite: `typecheck` exit 0, `lint` exit 0, unit tests 1299 passed,
  production build PASS, all database suites PASS.

## Production verification (not yet performed)

The exact deployed commit, applied migrations, and deployed Worker build were not
confirmed against the live environment from this workspace. Production sign-off
requires re-running the RLS attack suite against the live database and walking an
authenticated per-role journey. Until then the rows above are local-verified only.
