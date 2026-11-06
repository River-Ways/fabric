# AVZ-29 — Payment Verification Procedure (PREPARED, NOT EXECUTED)

Status: **prepared only.** No transaction has been initiated. This is the final
activity and requires explicit owner authorization before any step below runs.

## Why it is last

Payment verification spends real money and touches the live ledger. It is
deliberately sequenced after every credential-free gate is green, so that a
failure here cannot be confused with a defect that a local test would have
caught. Until it runs, the ADS gate cannot be YES: an unverified payment path is
the one thing that can convert ad spend into unrecoverable customer harm.

## Preconditions — all must be true before step 1

| # | Precondition | Why |
|---|---|---|
| 1 | Exact-SHA CI executed at the candidate SHA | A local-only green is not a release signal |
| 2 | Independent review returned PASS on the guard change | The tenant assertion is a security boundary |
| 3 | Live database migrated to the candidate's chain | Otherwise the browser and schema disagree |
| 4 | Edge functions deployed with real secrets | `subscription-management` derives the price server-side |
| 5 | Owner has authorized the transaction, amount and method | Spending real money is an owner decision |

If any precondition is false, stop. Do not run a partial payment check.

## What is being verified

The claim under test is that **the browser never decides payment success**. The
browser asks `paystack-verify`; the ledger is authoritative. Specifically:

1. A checkout creates a `payment_transactions` row in `pending`.
2. No entitlement is granted at `pending` or `processing`.
3. Only a provider-confirmed settlement moves the row to `success`.
4. The `success` transition unlocks the entitlement.
5. The receipt email is queued by the settlement trigger, and an email failure
   cannot break settlement.
6. The amount charged equals the server-derived `plan_price_cents`, not any
   value the browser supplied.

## Procedure

**Step 0 — record the baseline (read-only).**

```
select count(*) as tx_before from public.payment_transactions;
select count(*) as ent_before from public.business_entitlements;
```

**Step 1 — start a real checkout** for the smallest live tier, from the
candidate build, on the designated test account. Record the returned reference.

**Step 2 — assert the pre-settlement state.** Immediately after redirect, before
paying:

```
select status from public.payment_transactions where reference = '<ref>';
-- expected: pending
select * from public.business_entitlements where business_id = '<bid>';
-- expected: unchanged from baseline
```

This is the step that fails a browser-decides-success implementation. If the
entitlement has already changed, stop — the architecture claim is false.

**Step 3 — complete the payment** in the provider UI.

**Step 4 — assert settlement and the downstream consequences.**

```
select status, amount_cents, metadata->>'attribution'
from public.payment_transactions where reference = '<ref>';
-- expected: success; amount_cents = the server-derived tier price
select count(*) from public.email_events
where business_id = '<bid>' and template_key like '%receipt%';
-- expected: >= 1 (queued by the settlement trigger)
select * from public.business_entitlements where business_id = '<bid>';
-- expected: the paid tier, now unlocked
```

**Step 5 — assert idempotency.** Replay the provider webhook for the same
`event_id`. Assert the ledger still holds exactly one row for the reference and
the entitlement did not double-apply.

**Step 6 — assert attribution.** Confirm `attribution_revenue` counts the
transaction, and that the E2E/test classifier does not mislabel it as test
traffic (the payer is a real address, not a reserved `example.com` domain).

**Step 7 — assert the failure path.** Cancel a second checkout at the provider.
Confirm the ledger records `failed` and the entitlement never unlocks. A
payment path that has never been observed failing is not verified.

**Step 8 — record and roll back.** Attach the output to the closeout, then
reconcile the test transaction per the owner's instruction. Do not delete
financial evidence; classify it.

## Definition of done

Every assertion above returns its expected value, and the outputs are attached
to `AVZ-29_RELEASE_EVIDENCE.md`. Anything that cannot be asserted is recorded as
BLOCKED with the reason — not assumed to pass.

## Explicitly out of scope

- Changing prices, plans or provider configuration.
- Any production data migration.
- Any change to the ledger state machine.
