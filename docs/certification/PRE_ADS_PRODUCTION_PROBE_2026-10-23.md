# Pre-Ads Production Probe and Drift Report — 2026-10-23

Status: **NO-GO for paid ads.** Two launch-blocking findings, both requiring owner
decisions that no repository change can make.

## Candidate identity

Two SHAs appear in this package and the distinction matters.

| Role | SHA | Tree | Contents |
|---|---|---|---|
| **Code candidate** (what CI must certify) | `d8be11fc35e6acfba0f462fc21a5864205aa5f62` | `ade82528cf867c4653c9dc83a223dec5ca474f5c` | migrations, tests, workflows |
| **Evidence tip** (this document) | `3b2d3c3487db684a2012774032634fae9aa004f6` | `933e1002a0f6d6bd6de0ecb621ea2bd7d741c6a7` | code candidate + this file |

The delta between them is documentation only, and that is verifiable rather than
asserted:

```
git diff --name-only d8be11fc..3b2d3c34
  docs/certification/PRE_ADS_PRODUCTION_PROBE_2026-10-23.md
```

One file, documentation. So the verification results below were produced on code
tree `ade82528`, which is byte-identical to the code in the evidence tip. When CI
runs, it must run on `3b2d3c34` (or later) and its result applies to code tree
`ade82528` unless a later commit changes a non-documentation path.

- Probe: read-only, `2026-10-23T15:05:36Z`, Supabase project via `SUPABASE_DB_URL`
- Access mode: `default_transaction_read_only=on`, every statement a bare `SELECT`

## How the probe was kept read-only

`default_transaction_read_only=on` is set per invocation, and every statement is a
`SELECT` against the catalog or a `count(*)`. No DDL, no DML, no `cron.schedule`, no
webhook replay, no subscription or entitlement change. The setting was verified
before use:

```
select current_setting('transaction_read_only');   -- 'off' for the session default
```

Note that `transaction_read_only` reported `off` for the session, which is exactly
why the read-only guarantee here rests on the *statement set* being `SELECT`-only
rather than on the server enforcing it. A reviewer should treat the SQL as the
evidence, not the setting.

## Finding 1 — production cannot settle a payment at all

`settle_verified_paystack_payment` **does not exist in production**. The Paystack
webhook's settlement path is absent:

```
settle_verified_paystack_payment       ABSENT in production
apply_verified_paddle_lifecycle        ABSENT in production
paystack_reconcile_cron_authorized     present, service_role only
plan_price_cents                       present
```

The candidate defines it:

```
settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)
  SECURITY DEFINER, authenticated=false, service_role=true
```

This is consistent with the payment history. Every transaction production has ever
recorded failed:

```
payment_transactions  31 rows, all status='failed' (30 abandoned, 1 failed, 0 success)
subscription_payments  0
payment_webhook_events 0
subscription_invoices  0
```

So the never-completed-subscription state the owner reported is not a webhook or
entitlement defect. Production has no settlement function for the webhook to call.

The webhook has no fallback. `supabase/functions/paystack-webhook/index.ts` calls the
RPC directly on a provider-confirmed success and treats a failure as terminal:

```ts
const { data: settled, error: settlementError } = await admin.rpc(
  'settle_verified_paystack_payment', args,
)
if (settlementError || !['settled', 'already_settled'].includes(String(settled?.status))) {
  await finish('failed', settlementError?.message || 'atomic settlement returned no success')
  return json({ error: 'Settlement incomplete; retry or reconcile' }, 503)
}
```

On production that RPC does not exist, so a real charge today would take the
customer's money, fail at settlement, and return 503 with no entitlement granted.
**This is the reason the migration package must be deployed before the real payment
is authorized**, and the reason the real payment must remain the last step.

### The 31 historical failures are NOT explained by this

An earlier draft of this document claimed the 31 failed transactions recorded
"exactly this failure". That claim was wrong, and the correction matters because it
changes what is and is not proven.

`finish()` in the webhook only writes `payment_webhook_events`. It never sets
`payment_transactions.status = 'failed'`. The only path that marks a transaction
failed is a **provider-confirmed** terminal failure (`charge.failed` with status
`failed`/`abandoned`/`reversed`/`cancelled`). So a settlement error could not have
produced those rows. The production metadata confirms it:

```
status      count  paystack_status  gateway_response
failed        29   abandoned        The transaction was not completed
failed         1   abandoned        Awaiting Transfer
failed         1   failed           Denied by Fraud System.
success        0   -                -
```

And 29 of the 31 are test-harness artifacts, not customers:

```
test=true, test_reason=e2e@example.com_reserved_identity   29
```

**Zero rows ever reached `success`.** The settlement function was therefore never
invoked on production — it could not have been, since nothing got far enough. The
31 failures are 29 abandoned reserved-identity e2e attempts, 1 abandoned awaiting
transfer, and 1 fraud-denied charge. They say nothing about settlement.

What is proven is narrower and still sufficient to block the charge: the function
is absent, and the webhook's success path calls it with no fallback. The first
charge that actually succeeds will fail at settlement. That is an argument about the
code path, not about the historical data, and it is why this finding stands on its
own rather than needing the 31 rows as corroboration.

The candidate defines the function and the webhook's call matches its signature:
`settle_verified_paystack_payment(text,bigint,bigint,text,timestamptz,jsonb)`,
SECURITY DEFINER, `authenticated=false`, `service_role=true`.

## Finding 2 — production-only signup trigger is in no migration (drift, not a blocker)

Production carries a trigger on `auth.users` that **no migration defines**:

```
on_auth_user_created_defaults -> handle_new_user_defaults
```

Neither the trigger name nor the function name appears anywhere in
`supabase/migrations/`, and no other `ON auth.users` trigger does either. The
candidate therefore builds a database with no signup trigger, while production has
one. The direction matters: a schema diff that compares migration output to migration
output cannot see a production object that no migration ever created.

Its body only pre-creates two per-user rows:

```sql
insert into public.user_xp (user_id) values (new.id) on conflict (user_id) do nothing;
insert into public.user_learning (user_id) values (new.id) on conflict (user_id) do nothing;
```

**This does not block signup.** Both tables have lazy-insert paths on the candidate —
`award_xp_with_streak` inserts into `user_xp` with `on conflict do nothing`, and
`increment_user_learning` covers `user_learning` — and signup itself runs through the
`create_business_and_owner` RPC (`src/lib/onboarding.ts`), which is present and
`authenticated`-callable. So the missing trigger costs, at most, a deferred row
creation, not a broken journey.

It is recorded because it must be reconciled before the migration package is
approved: either the trigger is live behaviour to re-create, or it is dead code to
retire deliberately. Leaving it undecided means the converged database differs from
production in a way nobody chose.

## Finding 3 — two gamification RPCs are broken on production, and one is
## reachable from a launch-critical path

Retiring the production-only trigger (Finding 2) required proving the XP and
learning paths still work. Writing that proof found two functions that raise a
PL/pgSQL ambiguity error on every call, because they declare `RETURNS TABLE` OUT
parameters whose names collide with columns they select and carry no
`#variable_conflict` directive:

| Function | Error | Reached from |
|---|---|---|
| `award_xp_with_streak` | `column reference "xp_total" is ambiguous` | `src/lib/GamificationContext.tsx:270` (`awardXP`) |
| `check_achievements` | `column reference "achievement_id" is ambiguous` | same `awardXP` path, achievement unlock |

Both are confirmed present on production (same body, `prosecdef=true`). The caller
catches the error and only `console.error`s it, so the failure is silent: no XP is
awarded and no achievement unlocks, with no user-visible error. `award_xp_with_streak`
was written specifically to replace a client-side read-modify-write that lost XP
under concurrency, so the atomic path regressed the feature it was meant to repair.

This is a P1, not a P0: it does not block signup, payment or subscription
activation. It is recorded here because it was found while verifying a launch
prerequisite and because it is broken on production right now.

A scan of every plpgsql `RETURNS TABLE` function for the same collision without a
conflict directive returned exactly these two, so no sibling function is silently
broken the same way.

## Finding 4 — fresh-deploy schema drift made learning tracking fail on a new database

`user_learning.module_id` and `module_name` were `NOT NULL` on a freshly built
chain and nullable on production. Two conflicting definitions of the table exist:
`998_create_all_missing_tables.sql` declares them `NOT NULL` for a per-module
progress table, while the table that actually exists comes from
`037_analytics_events_system.sql`, which has `UNIQUE (user_id)` — one
personalisation row per user — and no module columns.

`20261008200500_shadowed_column_repair.sql` then sets `NOT NULL` only when it finds
no NULLs present. That is true on an empty fresh table and false on production,
which is why the two shapes diverged. `eventTracker.upsertLearningData()` writes
`user_id`, `learning_data`, `top_features` and `last_learning_at` and never supplies
a module, so the write failed on a fresh database and worked on production.

This matters beyond the one write: it means the chain used for CI and rehearsals
was not equivalent to production, which is exactly the condition that makes an
upgrade rehearsal unreliable.

## Finding 5 — deploying the settlement function alone would not settle a payment

Finding 1 is that `settle_verified_paystack_payment` is absent from production, so
no charge can settle. Preparing to deploy it showed that adding the function is
not sufficient by itself.

The function writes three tables with an `ON CONFLICT` target:

| Table | Conflict target |
|---|---|
| `payments` | `(business_id, idempotency_key)` |
| `subscription_payments` | `(provider, provider_payment_id)` |
| `business_subscriptions` | `(business_id)` |

PostgreSQL refuses an `ON CONFLICT` whose target has no matching unique index:

```
ERROR: there is no unique or exclusion constraint matching the ON CONFLICT specification
```

This is a statement parse error, not a data condition. It fires on the first
successful charge and cannot be worked around by retrying the webhook.

Production is missing four unique indexes that this candidate adds:

| Table | Columns | Predicate |
|---|---|---|
| `payments` | `(business_id, provider, provider_reference)` | `provider = 'paystack' AND provider_reference IS NOT NULL` |
| `payments` | `(business_id, provider, provider_reference)` | `provider = 'paddle' AND provider_reference IS NOT NULL` |
| `subscription_payments` | `(provider, provider_payment_id)` | `provider = 'paystack' AND provider_payment_id IS NOT NULL` |
| `subscription_payments` | `(provider, provider_payment_id)` | `provider = 'paddle' AND provider_payment_id IS NOT NULL` |

Consequence: the settlement insert into `subscription_payments` would abort on
production even with the function deployed, and the payment would be recorded by
Paystack but never become a subscription. This is the same class of failure as
Finding 1 and it is a hard blocker for the real-payment test.

Reproduced directly rather than inferred from the catalog: dropping the paystack
arbiter on the candidate chain and running the function's own insert raises the
error above. `tests/database/55_settlement_path_preconditions.sql` pins the
preconditions, including a negative control that removes the paystack arbiter and
shows the insert aborts. The suite is read-only, so it can be run against
production to determine readiness.

One detail that matters for how the check is written: a partial unique index only
serves as an arbiter when its predicate is implied by the statement's `WHERE`.
Because paystack and paddle indexes share a column list and differ only in
predicate, a column-only catalog check would accept the paddle index as the
arbiter for a paystack insert. The test therefore executes each statement and
classifies the outcome, rather than inspecting `pg_indexes`.

### Payments table drift

The same comparison shows `payments` has drifted substantially. Production is
missing 26 columns the candidate has, including most of the columns the
settlement function writes (`method`, `description`, `status`,
`allocation_status`, `paid_at`, `metadata` and others). Production also has five
columns as `NOT NULL` that the candidate treats as nullable
(`allocation_status`, `business_id`, `description`, `method`, `status`), and
carries five columns the candidate does not
(`business_subscriptions.billing_country_code`, `invoices.idempotency_key`,
`invoices.issued_at`, `invoices.source_id`, `invoices.source_type`).

Every column the settlement function writes was checked individually against
production and is present, so the column drift is not itself the blocker. It is
recorded because it confirms the two schemas diverged materially and because the
production-only columns need a deliberate decision: `invoices.source_id` and
`invoices.source_type` are absent from the candidate, so a naive migration must
not be assumed to preserve them.

## Finding 6 — production-only objects, and which of them are load-bearing

The candidate and production diverged materially. The full comparison is
generated reproducibly by `scripts/reconcile-production-objects.sh` and saved as
`PRODUCTION_RECONCILIATION_2026-10-23.md`. Counts:

| Object | Candidate | Production |
|---|---|---|
| Functions | 792 | 655 |
| Distinct function names | 750 | 641 |
| Triggers | 307 | 265 |
| Unique indexes | 729 | 719 |

Production has **72 function names** and **47 triggers** the candidate does not.
The count is less important than which are load-bearing, so the script answers
that question directly rather than only listing objects.

### What the comparison rules out

Every RPC the application and Edge Functions call — 288 distinct names extracted
from `src/` and `supabase/functions/` — resolves against the candidate. **None is
missing.** So the production-only functions are not load-bearing for the app:
they are superseded implementations, dead code, or features outside this release.

Fourteen RPCs the app calls are new in this release and absent from production,
which is expected and confirms the candidate is a strict superset on the paths
the app uses:

`account_deletion_cron_authorized`, `can_export_business_data`,
`can_export_scoped_data`, `deactivate_org_unit`,
`get_public_booking_availability`, `get_public_booking_context`,
`my_security_events`, `post_goods_receipt`, `reconcile_email_campaign`,
`record_announcement_view`, `record_business_capture`,
`save_draft_purchase_order`, `staff_hr_sensitive`, `staff_visible_birthdays`.

### The triggers that do need a decision

A missing trigger is a behavioural divergence, not just an absent object:
production performs work on write that the candidate will not. Two stand out.

**`post_invoice_to_ledger` on `invoices`.** Production fires this on every
invoice write. The candidate does not define a function by that name at all; it
has `avenize_post_invoice_to_ledger` instead. So production auto-posts invoices to
the ledger via a trigger, and the candidate's invoice ledger posting is reached
differently. Because the settlement path updates `invoices` (`amount_paid`,
`balance`, `status`), this needs a deliberate decision about whether the trigger
is retired, renamed, or preserved — it must not be dropped by accident.

**`on_business_created_defaults` on `businesses`.** Production seeds defaults on
business creation through this trigger, whose function
`handle_new_business_defaults` *is* present in the candidate but is not wired to
a trigger there. Business creation is on the paid-ads signup path, so whether the
candidate seeds the same defaults through a different route needs confirming
before deployment.

The remaining production-only triggers are the `evt_canonical_*`,
`graph_canonical_*` and `audit_canonical_*` families on canonical tables
(`leads`, `quotes`, `projects`, `tasks`, `sales_orders`, `purchase_orders`,
`payroll_records`, `goods_receipts`, `resource_allocations`, `lead_requests`),
plus `enforce_*_state` guards on the demand tables. These maintain derived
canonical/audit state; whether they are superseded or simply unwired has to be
established rather than assumed.

### Two authorization-relevant index differences

`platform_admins` differs in shape between the two databases: production is
`(user_id PK, role, is_active, created_at, updated_at, email, label)`, the
candidate is `(id PK, email NOT NULL UNIQUE, label, created_at)`. Both are
created with `CREATE TABLE IF NOT EXISTS`, so **production keeps its own shape**
and the candidate's definition is a no-op there. `is_platform_admin()` is
byte-identical on both sides and matches on email, which both shapes carry, and
no code or migration reads `platform_admins.id`, `.role` or `.is_active`. So this
difference is benign — but it must not be "corrected" by a migration, because
dropping production's `role` and `is_active` would destroy operator metadata.

`staff` carries a production-only constraint that the candidate lacks:
`staff_user_business_unique UNIQUE (user_id, business_id)` (plus
`staff_user_id_unique_nonnull`). The candidate has only
`UNIQUE (business_id, user_id)`. The difference is that production's partial
indexes also permit a staff row with a NULL `business_id`, subject to one row per
user. This is authorization-adjacent — it constrains how many memberships a user
can hold — so it needs an explicit decision rather than being silently dropped.

### Consequence

None of this blocks the real-payment test by itself, and none of it is a
regression: these are pre-existing divergences between the candidate and
production. It does mean the migration package must state a disposition for each
class above, and that convergence cannot be verified by "the migration ran".

## Function drift

Plpgsql function counts: production 594, candidate 625.

- **70 functions exist in production but not in the candidate.** Twelve of them are
  referenced by no migration at all, including `calculate_invoice_balance`,
  `cancel_invoice`, `create_credit_note`, `issue_invoice`, `reconcile_invoice_vat`,
  `vat_reconciliation_summary`, `generate_invoice_number`,
  `create_idempotent_invoice`, `detect_invoice_vat_exception`,
  `financial_integrity_snapshot`, `resolve_vat_exception`, `get_context_pricing`.
- **101 functions exist in the candidate but not in production**, including
  `apply_verified_paddle_lifecycle`, `settle_verified_paystack_payment`,
  `bootstrap_business` and `accept_invite`.

Production guards 60 functions with `assert_business_access`; the candidate guards
114. The candidate's set is a strict superset apart from the twelve missing
functions, so the guard *coverage* grew rather than shrank — but coverage on
functions that do not exist in production is not coverage.

## The convergence defect fixed in this candidate

Independent of the drift above, the hardening had broken a scheduled job. Measured
on the converged chain as `service_role` with no JWT:

```
select public.detect_customer_inactive_all(90);
  candidate (before fix) -> ERROR: Authentication required (42501)
  base                   -> 0
```

`detect_customer_inactive_all` is the entire body of the
`avenize-detect-customer-inactive` cron job (`0 2 * * *`). Production carries no
guard there, so converging would have silently stopped issuing `CustomerInactive`
events — a missing-event failure, not a visible error. It was the only scheduled
entry point affected; `compute_all_business_health`, `refresh_all_business_metrics`,
`run_all_recommendation_rules` and `scan_all_business_data_quality` all returned
normally.

Fixed in section B2 of the closure migration, with a regression assertion in
`tests/database/52_tenant_guard_injection_scope.sql` GROUP 6 that fails when the
function is re-guarded by hand.

## Non-charge payment verification, and what blocks the full rehearsal

The real-money charge must be the last test, so the payment path was verified
without charging anyone. The strongest evidence is the existing end-to-end suite,
which drives the real service-role path — settlement, then the sync trigger, then
entitlement — rather than calling the pieces separately, because the defects it
was written for lived in the seams between them:

```
tests/database/47_verified_payment_entitlement_journey.sql
  PASS: verified payment settles, activates entitlement, and replays idempotently

tests/database/07_paystack_atomic_settlement.sql
  ATOMIC PAYSTACK SETTLEMENT LOCAL TEST PASS
  ATOMIC FAILURE ROLLBACK LOCAL TEST PASS
  CONFLICTING ACCOUNTING REPLAY TEST PASS
```

Together these cover the Phase 4 non-charge requirements: settlement RPCs exist
with correct privileges, duplicate delivery is idempotent, a failed settlement
does not activate entitlements, a successful settlement activates exactly one
entitlement, and ledger and audit rows reconcile. All pass on the candidate.

### The rehearsal cannot be run faithfully in this environment

The plan is to rehearse the exact migration on an isolated, production-equivalent
database. That is not possible here, and the reason should be stated rather than
worked around.

Production's schema was captured read-only (`pg_dump --schema-only`, 537 tables,
655 functions). Replaying it needs four external schemas the sandbox lacks:

| Schema | Used for | Available here |
|---|---|---|
| `extensions` (PostGIS) | `geography`, `st_distance`, `st_setsrid`, `st_makepoint` on location columns and distance checks | **no** — `postgis` is not in `pg_available_extensions` |
| `vault` | `vault.decrypted_secrets` for the reconciliation cron secret | no |
| `storage` | `storage.buckets` in a bucket-health function | no |
| `auth` | `auth.uid()`, `auth.users`, `auth.jwt` (584 and 79 references) | shimmed |

PostGIS is load-bearing: `field_visits.customer_location` is
`extensions.geography(Point,4326)` and several functions call `st_distance`. A
rehearsal database without PostGIS cannot accept production's DDL, and stubbing
PostGIS would change the behaviour under test.

So the rehearsal is genuinely blocked on the environment, not on the repository,
and it must be run where PostGIS is present — a Supabase branch database, or a
local Postgres with PostGIS installed. Until then the migration plan is
**unrehearsed against production's real shape**, and that is a NO-GO condition for
Controlled Action 3.

## Verification performed

- Chain build: `applied=495 failed=0`.
- 29/29 suites pass on the final candidate, including every suite the required CI
  workflows run plus `42_paddle_atomic_settlement`, `16_cross_module_journeys`,
  `52_tenant_guard_injection_scope` and the ported CL-49 matrix.
- **CL-49 ported.** The owner-required NULL-contract authorization matrix existed
  only on `fix/org-unit-write-boundary-convergence`, which is not an ancestor of
  this candidate, so it was absent from the release candidate. It could not be
  ported verbatim: it was written against the older `assert_business_access`, which
  delegated to `is_business_member` and treated every JWT-less session as authorized
  by design. This candidate's helper refuses a session with no `auth.uid()` before
  membership is consulted — the very hole this workstream closes — so the one
  assertion `cost_governor_rollup(explicit id) runs for service_role` encoded the
  old behaviour and failed. It now asserts refusal, which is the correct end state.
  The security-critical half passes unchanged: `create_invoice(NULL)` resolves to
  the caller's own business, own id succeeds, and another tenant's id and a
  nonexistent id are both refused. The negative control still fires.
- CL-49 is wired into `ci.yml` so it cannot be dropped by omission again.
- Negative control: re-guarding `detect_customer_inactive` makes the GROUP 6
  assertion fail, so the test detects the defect rather than passing vacuously.
- `JOURNEY 7` non-member fixture corrected: it named `cc...002`, which JOURNEY 3
  hires into the business, so the denial assertion could never fire.

Tests `01`–`03` fail locally for want of the `pgtap` extension, which is not
installed here; they are not in either CI workflow's list. Tests `10`–`13` pass on a
fresh chain and fail only when run after other suites leave residue in a shared
database; CI runs each suite against a freshly migrated database.

## What is blocked, and on whom

**GitHub Actions cannot run at all, on any branch.** This is an account-level
condition, not a repository one:

- Every job reports `runner_id=0`, `runner_name=''`, `steps=[]`, and fails in 2–6s.
- The diagnostic `Runner Probe` workflow, which has no `uses:`, no secrets and
  `permissions: {}`, fails the same way — so the cause is upstream of workflow
  content.
- 300 of the most recent 300 runs across all branches failed; none succeeded.
- `docs/operations/CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md` records the confirmed
  cause: a GitHub Free account with the 2,000 included private-repo Actions minutes
  exhausted and the spending limit at $0, so usage is blocked until the quota resets.

The candidate's CI evidence therefore cannot be produced yet. The zero-cost remedies
are a self-hosted runner, waiting for the quota reset, or making the repository
public — all owner decisions.

## Required owner decisions

1. **GitHub Actions allowance.** Restore a runner lane so the required workflows can
   execute on `e80c951b`. Until then no candidate can carry CI evidence.
2. **`handle_new_user_defaults`.** State whether the production-only signup trigger
   is live behaviour to re-create or dead code to retire, so the migration set can be
   written to match. This is drift, not a launch blocker: lazy-insert paths cover both
   tables and signup runs through `create_business_and_owner`.
3. **Production migration approval.** Only after (2), and after the drift list above
   is reconciled against the intended end state.

No production write, no webhook replay and no live charge is authorized by this
document. The real Paystack payment remains the last step and is **not** authorized
while Findings 1 and 2 stand.
