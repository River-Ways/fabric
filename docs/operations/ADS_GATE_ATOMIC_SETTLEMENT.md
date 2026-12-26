# Ads Gate F-04 — Atomic Settlement

**Status: APPLIED TO THE PRODUCTION DATABASE — edge functions NOT deployed.**
The migration is live and verified (see matrix revision 7). The edge code that
calls it is not, so production behaviour is unchanged until it is.
**Migration:** `supabase/migrations_pending/20261225200000_settle_payment_atomic.sql`
**Privilege closure:** `supabase/migrations_pending/zzzzzzzzzzzzzzzzzzzzzzzzz_settle_payment_grants.sql`
**Database suite:** `tests/database/46_settlement_atomicity.sql` (written, not run, not wired)
**Controls:** `tests/frontend/lib/settlementAtomicity.test.ts`
**F-04 change set:** `1d5a374e3e77fd48a3804dd825ceb4373a7678d1`
**Decision:** Ads Gate remains **NO-GO**. This is *implemented and locally
verified*, not certified. Transactional and concurrency evidence is explicitly
open until executed.

---

## 1. The defect, traced

Both settlement paths performed the same sequence as **independent PostgREST
calls**, each its own transaction:

`paystack-verify` (`browser_return`):

| # | Write | Transaction |
| --- | --- | --- |
| 1 | `payment_transactions` → `status='success'` (the claim, guarded `status='pending'`, then `'processing'`) | commits |
| 2 | `business_subscriptions` upsert → `status='active'` | commits separately |
| 2a | `business_entitlements` write, via the `AFTER` trigger on the upsert | commits with #2 |
| 3 | `subscription_payments` SELECT then INSERT | commits separately |

`paystack-webhook` had the same shape plus `payment_webhook_events` bookkeeping,
and for invoices it also wrote `invoices` and `payments`.

**Failure boundary.** If #2 failed after #1 committed:

```
payment_transactions.status = 'success'
business_subscriptions      = unchanged   → no active plan
business_entitlements       = unchanged   → no access
```

The customer paid and received nothing. Worse, the browser-return path could not
repair it: the retry found `status='success'`, so the claim was already spent and
the settlement block was skipped entirely. It returned `success` again, from a
state that had never been completed. Only a re-delivered webhook could repair
it, and only if one arrived.

`subscription_payments` had a second, quieter defect: `provider_payment_id` has
**no unique constraint** (migration 042), so the SELECT-then-INSERT was racy on
its own, and the `23505` branch it swallowed could never fire.

---

## 2. The fix

One database function, one transaction:

```sql
select ... from payment_transactions
 where provider = ? and provider_reference = ?
 for update;                       -- serialises concurrent callers
-- guards: unknown / already settled / not settleable
update payment_transactions set status='success', ...
insert into business_subscriptions (...) on conflict (business_id) do update ...
   -- the AFTER trigger writes business_entitlements inside this same transaction
insert into subscription_payments (...) where not exists (...)
```

Every statement is inside the function body, so PostgreSQL commits them together
or rolls them all back. A failure leaves the ledger `pending` — retryable by
construction, and the browser-return retry now works because the claim was never
consumed.

**Why the row lock is the concurrency control.** A webhook and a browser return
can arrive together. Both call `settle_payment`; the second blocks on
`for update` until the first commits, then observes `status='success'` and is
told `already_settled`. No advisory locks, no application-level check, and no
unique index on `subscription_payments` — the single-entry function makes the
race impossible by construction, which avoids deleting duplicate financial rows
to build an index on live data.

**Tenant isolation.** The function takes no `business_id`. It derives the
business from the ledger row keyed by `(provider, reference)`, so a caller cannot
settle a business it did not name in the ledger. Membership is re-resolved in the
edge function against `ledger.business_id` before the call, unchanged.

---

## 3. Behaviour changes the reviewer must accept

| Change | Before | After | Why |
| --- | --- | --- | --- |
| Period end date | verify: `now() + 30/365 days`; webhook: `paid_at + 1 month/year` | `paid_at + interval '1 month'/'1 year'` | The two paths disagreed. A calendar month is what a monthly plan means; 30 days drifts. |
| `plan_name` | verify: stored `plan_name` metadata or code; webhook: hardcoded map | `initcap(plan_code)` | Identical output for all five canonical codes, one source. |
| Already-settled ledger | webhook re-ran the subscription upsert (repair); verify skipped | both call `settle_payment`, which repairs only when the subscription is missing or stale | Keeps the webhook's self-healing property, removes the double-write. |
| Webhook response for a replay | `{status:'already settled'}` | `{status:'already_settled'}` | Paystack only reads the HTTP status; the string was inconsistent with verify. |

Every one of these is a deliberate, documented change — not a side effect.

---

## 4. Scope, and what is still broken (F-04b)

Fixed: the ledger transition, the subscription write and the entitlement write
commit or roll back together.

**Still not atomic (F-04b, OPEN):** invoice settlement (`invoices.amount_paid`)
and accounting settlement (`payments`) remain separate statements after the RPC.
They now run **only on the call that actually settled the ledger**, never on an
idempotent replay — which prevents the double-add that a naive refactor would
have introduced, but does not make them atomic. A failure between them leaves the
invoice unreconciled while the payment is settled.

Do not read F-04 as "settlement is atomic". It is atomic **for the entitlement
path**.

---

## 5. Deploy order

1. Apply the migration and its privilege closure.
2. Run `46_settlement_atomicity.sql`; wire it into `scripts/verify-local-ci.sh`.
3. Deploy `paystack-verify` **and** `paystack-webhook` together.

Reversing 1 and 3 breaks both paths completely: `settle_payment` does not exist,
the RPC fails, and every settlement returns 500 with the ledger left `pending`
(fail-closed — no false success, but no sales either). Unlike F-02, this cannot
degrade gracefully; a payment that cannot settle is a payment that cannot sell.

---

## 6. Rollback

Additive: one new function, no change to existing objects.

```sql
begin;
drop function if exists public.settle_payment(text, text, timestamptz, jsonb);
commit;
```

Revert both edge functions to their previous builds. **Order: revert the edge
functions first**, then drop the function, otherwise every settlement 500s in
between.

Rollback restores the partial-state defect exactly as it was, including the
unrepairable-from-browser case. There is no data to migrate back: the function
introduces no table and no column.

---

## 7. Atomicity claim, honestly bounded

The SQL has **never been executed**. No PostgreSQL has parsed it in this
environment (no local server, no Docker, no `psql`). What has been checked:

- balanced dollar-quote delimiters and parentheses (structural scan);
- the TypeScript callers type-check and both edge functions parse under esbuild;
- 12 source-contract and mapping tests pass.

What that does **not** cover: whether the PL/pgSQL compiles, whether
`for update` behaves as reasoned, whether the trigger ordering is as assumed, or
whether the rollback in GROUP 3 actually happens. Those require a database.

**The concurrency proof is outstanding.** Two connections racing the same
reference have not been executed. The reasoning (row lock serialises; second
caller sees `success`) is sound but unproven; the specification's own standard
says a passing unit test is not proof of persisted database behaviour.

---

## 7a. A security gate was amended — disclosure

`scripts/security/audit-payment-entrypoints.mjs` asserted the *inline* claim
pattern (`\.eq('status','pending').select('id')`) in both edge functions. F-04
removes that pattern, so the gate failed — correctly, since it cannot see the new
mechanism.

The gate now accepts either the inline claim **or** a call to `settle_payment`,
and still fails if neither is present. This is a widening of an accepted
mechanism, not a waiver: the RPC is a single transaction that locks the ledger
row, which is strictly stronger than a conditional UPDATE that committed before
the dependent writes. The old assertion remains live for any path that does not
delegate. Recorded here because changing a security control to make a change pass
is exactly the kind of edit that must never happen silently.

## 8. Promotion checklist

1. Read the migration and §3's behaviour changes.
2. `git mv supabase/migrations_pending/*.sql supabase/migrations/` (F-02 and F-04
   files together, in filename order).
3. Apply to an isolated database; run `45_conversion_identity.sql` and
   `46_settlement_atomicity.sql`.
4. Wire both suites into `scripts/verify-local-ci.sh`.
5. Run a genuine two-connection concurrency check: open `psql` session A, `begin;
   select settle_payment(...)` without committing, then session B calls it —
   B must block, and after A commits, B must return `already_settled`. Record it.
6. Regenerate the contract manifest.
7. Apply to live, then deploy both edge functions together (§5).
8. Update the matrix with the new evidence and exact SHAs.
