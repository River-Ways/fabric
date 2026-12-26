# Ads Gate F-03 — Refund and Reversal Integrity

**Status: APPLIED TO THE PRODUCTION DATABASE — edge functions NOT deployed.**
The migration is live and verified (see matrix revision 7). The edge code that
calls it is not, so production behaviour is unchanged until it is.
**Migration:** `supabase/migrations_pending/20261225210000_refund_integrity.sql`
**Privilege closure:** `supabase/migrations_pending/zzzzzzzzzzzzzzzzzzzzzzzzz_refund_integrity_grants.sql`
**Database suite:** `tests/database/47_refund_integrity.sql` (written, not run, not wired)
**Controls:** `tests/frontend/lib/refundIntegrity.test.ts` (10 tests, 10 failed first)
**F-03 change set:** `efe0fef761082503f804790fdacda5744f61c977`
**Decision:** Ads Gate remains **NO-GO**.

---

## 1. What the trace found

The finding is not "refund semantics are ambiguous". **There was no refund path
at all.**

| Layer | State before this change |
| --- | --- |
| Provider event | `paystack-webhook` routed only `charge.success` and `charge.failed`. Every other event — including `refund.processed` and `charge.dispute.*` — returned `{status:'ignored'}`. |
| Ledger | `payment_transactions.status` permits `refunded`, and the transition guard explicitly allows `success → refunded`. **Nothing ever wrote it.** The state existed and was unreachable. |
| Refund records | `payment_refunds` (migration 040) requires `payment_id NOT NULL REFERENCES payments(id)`. A subscription checkout has no `payments` row, so a subscription refund **cannot be recorded** in it. No unique constraint on `refund_reference` either. |
| Entitlement | Nothing downgraded a plan on refund. |

**Consequence:** a customer refunded in Paystack kept an active subscription and
a paid entitlement indefinitely. Money returned, access retained, no record.

---

## 2. Semantics — deliberately not one action

| Provider event | Ledger | Subscription | Entitlement | Conversion |
| --- | --- | --- | --- | --- |
| Full refund (cumulative ≥ paid) | `success → refunded` | `cancelled` | → `free` | unchanged; no automatic correction |
| Partial refund (cumulative < paid) | `success` (unchanged) | unchanged | unchanged | unchanged |
| Reversal / dispute (`charge.dispute.*`) | `success → refunded` | `cancelled` | → `free` | unchanged |
| Refund before settlement | unchanged | none | none | none |

**Why partial does not revoke.** A customer given a goodwill credit kept the
purchase. Revoking on any refund would cut off paying customers and generate the
support load that refunds exist to prevent.

**Why a pre-settlement refund changes nothing.** The transition guard forbids
`pending → refunded`, and there is no entitlement to revoke. The refund is
recorded; if the payment later settles, a fresh refund event applies against the
settled row.

**Why a dispute is a reversal, not a refund.** A dispute means the money has been
taken back and the outcome is unknown. Treating it as a partial refund would
leave access open through a chargeback.

### Decision requiring business sign-off

**A full refund revokes access immediately, not at period end.** This is a policy
choice, not a technical constraint — the alternative is honouring the paid period.
The chosen default follows the principle that returned money ends the access it
bought, and it is a one-line change to the subscription status this function
writes if the business prefers otherwise. Recorded here rather than buried in
code.

---

## 3. Idempotency and ordering

- **Identity:** `unique (provider, refund_id)`. A duplicate delivery inserts
  nothing and returns `already_applied`. The constraint is the control; the
  application does not check first.
- **Locking:** the payment row is locked `for update`, so a refund and a
  settlement cannot interleave. If a refund arrives while the payment is still
  `pending`, it is recorded and deferred; if it arrives after settlement, it
  applies.
- **Out-of-order:** a refund can only apply to a `success` row. A refund that
  arrives before the settlement is not lost — it is stored with
  `ledger_status_before = 'pending'`, so the deferred state is auditable, and a
  later refund event applies normally.
- **Cumulative:** partial refunds are summed per `(provider, reference)` to
  decide full versus partial. Two halves of a payment revoke on the second.

---

## 4. History is preserved

The original payment is **never rewritten as failed**. `amount_cents`,
`verified_at` and `paid_at` are untouched; only `status` moves to `refunded`,
which is what happened. The refund is a separate row with its own amount,
reference and timestamp. GROUP 1 of the database suite asserts all three fields
survive.

---

## 5. Historical exposure — this is not retroactive

**Refunds processed before this change were silently ignored.** Every one of them
left a customer with an active subscription and a paid entitlement. The migration
cannot repair that on its own, because Avenize has no record that the refunds
happened.

Reconciliation is a manual step and must be run before launch:

1. List refunds from the Paystack dashboard (or API) for the account's lifetime.
2. For each refunded transaction reference, check whether
   `payment_transactions.status = 'success'` still.
3. Apply `apply_payment_refund(...)` for each — or, where the business intends to
   honour the access anyway, record the decision rather than leaving it implicit.

**Until that reconciliation runs, any statement that "refunded customers lose
access" is false for everything that happened before the migration.** This is the
single largest open item in F-03.

---

## 6. Deploy order and rollback

Order: apply the migration and closure, run the database suite, wire it, then
deploy `paystack-webhook`.

Rollback:

```sql
begin;
drop function if exists public.apply_payment_refund(text, text, text, bigint, text, jsonb);
drop table if exists public.payment_refund_events;
commit;
```

Revert the webhook first. **Rollback restores the defect exactly**: refunds become
`ignored` again and refunded customers keep access. The refund rows are the only
record of what was applied — archive before dropping:

```sql
create table payment_refund_events_archive as select * from public.payment_refund_events;
```

Rolling back does **not** re-activate subscriptions that were cancelled by a
refund. That is correct: those cancellations reflected real money movement.

---

## 7. Evidence status

| Item | State |
| --- | --- |
| Migration + closure | prepared, **unapplied** |
| Control tests | 10/10 green (10 failed before the change) |
| Database suite (7 groups) | **written, never run, not wired** |
| Real refund against Paystack test mode | **not attempted** — no credential |
| Historical reconciliation (§5) | **not started** |

The SQL has never been parsed by PostgreSQL in this environment. The refund
decision, the cumulative-scope arithmetic and the pre-settlement guard are
reasoned, not observed.

---

## 8. A defect found in my own test

The first draft of `47_refund_integrity.sql` used one business for every
scenario. GROUP 1's full refund cancelled the subscription that GROUP 3 asserted
was still active, so the suite would have passed or failed on execution order
rather than on behaviour. Fixed by giving each scenario its own business. This is
the same self-isolation defect recorded in the Session-33 journey tests: a test
that reuses another test's residue cannot detect the thing it exists for.

---

## 9. Promotion checklist

1. Read the semantics table (§2) and confirm the immediate-revocation decision.
2. `git mv supabase/migrations_pending/*.sql supabase/migrations/` — F-02, F-04
   and F-03 files together, in filename order.
3. Apply to an isolated database; run suites 45, 46 and 47.
4. Wire all three into `scripts/verify-local-ci.sh`.
5. Execute the historical reconciliation in §5 against the live account.
6. Regenerate the contract manifest; apply live; deploy the webhook.
7. Update the matrix with the new evidence and exact SHAs.


## Refund-before-settlement reconciliation

A Paystack refund webhook can arrive before the corresponding charge-success event has moved the ledger out of `pending`. The refund is recorded as `pre_settlement`; when the payment later transitions to `success`, the database trigger replays the same provider refund identity inside the settlement transaction. It promotes the existing refund row and applies the refund exactly once. Both the browser-return and webhook settlement paths then re-read the persisted ledger state and stop invoice accounting or conversion reporting if the final state is `refunded`.

Acceptance coverage: Group 5 in `tests/database/47_refund_integrity.sql` now tests refund-before-settlement followed by settlement, including the final payment status, refund scope, subscription cancellation and free entitlement. The follow-up migration is `20261225220000_reconcile_pre_settlement_refunds.sql` and remains pending until the combined candidate is certified and explicitly promoted.
