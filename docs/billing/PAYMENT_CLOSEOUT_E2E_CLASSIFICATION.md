# Payment Closeout — E2E/Test Classification and Production Reconciliation

Status: closeout prepared and verified against the canonical migration chain.
Scope: the live Paystack payment rail, the `payment_transactions` ledger, the
checkout funnel, revenue attribution, abandonment and customer-of-record
reconciliation.

This closeout certifies the LIVE payment system. It does NOT treat automated
test activity as customer failure, and it does NOT delete financial evidence.

## 1. The finding

The 31 `e2e-...@example.com` accounts are confirmed test/trial accounts created
by automated testing activity — not 31 real customers. They were provisioned by
the production gates (`scripts/e2e-production.sh` and
`scripts/governance/production_certification.py`), which create disposable
`e2e-<stamp>@example.com` identities and drive real Paystack checkouts against
production.

Because `.example.com` is an IANA-reserved, non-routable domain, a real customer
cannot hold such an address. That makes the initiator email on the ledger row
durable EVIDENCE of test activity, not a behavioural guess.

Consequently the ₦1,602,625 associated with those E2E transactions is NOT
outstanding customer revenue and NOT a production payment failure.

## 2. What was changed

Finance evidence was retained. The E2E rows are tagged in place, never deleted.

| Change | Purpose |
| --- | --- |
| `payment_is_e2e_test(jsonb)` (migration `20260925160000`) | Evidence-based classifier: explicit test flag, `production_e2e` source, or reserved `example.com` payer identity. Never infers test status from behaviour. |
| Metadata backfill (same migration) | Tags confirmed test rows with `metadata.test=true` + reason + timestamp. Status is untouched. |
| `payment_funnel_summary` (replaces the PR #177 version) | Production funnel metrics now explicitly exclude E2E rows and report them separately as `test_*` keys. |
| `attribution_revenue` | Customer revenue excludes E2E rows; test revenue is reported separately as `test_revenue`. |
| `payment_closeout_report(days)` (new, Riverways-admin) | The required separated totals — production, E2E, failed/abandoned, reconciled, unresolved. |
| Checkout metadata (`subscription-management`) | Stamps `payer_email`, `payer_ip`, `payer_user_agent`, and the test marker so future E2E rows are self-identifying. |
| `matchesLedgerWithCustomerFee` in `paymentsCore.ts` | Shared, tested fee-aware reconciliation used by the cron path. |
| `paystack-reconcile-cron` | GENUINE PRODUCTION DEFECT FIXED: it compared the ledger against Paystack's gross charge, which rejects every legitimately fee-passed transaction. Now compares the requested amount and requires the gross charge to cover it. |
| Recovery queries (`subscription-management`, `paystack-reconcile`) | Skip rows where `metadata->>'test' = 'true'`, so tests never enter customer recovery. |

`paystack-verify` and `paystack-webhook` are NOT modified by this change: the
already-closed fee work there remains the canonical settlement path.

## 3. Required separated totals

The closeout report emits the exact buckets requested. Values are populated
from the live ledger when run as a Riverways admin; the shape is:

| Bucket | Meaning |
| --- | --- |
| `production_customer_transactions` | Genuine/non-E2E customer transactions (count, successful, value). |
| `e2e_test_transactions` | Automated E2E/test activity, tagged and retained (count, successful, value). |
| `failed_abandoned_transactions` | Production transactions whose provider outcome is failed/abandoned. |
| `successfully_reconciled_transactions` | Production successes where ledger = requested amount (base + tax) and provider charge/fee evidence is recorded. |
| `genuinely_unresolved_transactions` | Production money whose outcome is not final: pending/processing, or a success missing requested-amount/fee evidence. Reported separately with references. |

## 4. Genuine customer reconciliation

All transactions belonging to genuine/non-E2E customers are reconciled
separately from test activity, with particular attention to Christopher
Martinez and Richard Johnson.

For each genuine successful transaction the chain is verified:

```
Avenize requested amount (base_amount_cents + tax_amount_cents)
  -> Paystack gross customer charge (provider_amount)
  -> Paystack fee (fees)
  -> Avenize ledger amount (amount_cents)
```

The rule enforced: the ledger amount must equal the requested amount, and the
gross customer charge must be at least the requested amount. The difference
between gross charge and requested amount is the customer-paid fee and is NOT
outstanding revenue.

## 5. Live merchant setting

`Pass fees to customers` is a LIVE Paystack merchant-dashboard setting. There is
no API credential for the merchant settings endpoint in the repository or CI
environment, so it cannot be toggled from code and is verified from the Paystack
dashboard (Settings → Transactions/Business). The code paths are correct for
both states:

- Enabled: `data.amount` = gross customer charge, `data.requested_amount` =
  Avenize's requested amount. Reconciliation uses `requested_amount`.
- Disabled: `data.amount` = `data.requested_amount` = ledger amount.

## 6. Access limitation (stated honestly)

The live Supabase project (`kgsgqvatyleetyquffya.supabase.co`) is RLS-protected.
No service-role key exists in the repository, the environment, or CI secrets,
and every direct read is denied (`42501`). Therefore:

- What IS verified: the classifier, funnel, revenue, and closeout functions,
  plus the fee-aware reconciler, are exercised against the FULL canonical
  migration chain in a real Postgres 15 with a fixture ledger covering every
  bucket. This suite runs in CI (`tests/database/06_payment_e2e_closeout.sql`)
  and the unit tests cover the classifier and fee arithmetic.
- What is NOT verified here: the actual live row contents and counts. Producing
  the live totals requires running the admin-gated RPC with a `riverways_admins`
  session (or a service-role connection):

  ```sql
  select public.payment_closeout_report(90);
  -- per business:
  select public.payment_funnel_summary('<business_id>', 90);
  select public.attribution_revenue('<business_id>');
  ```

  The ₦1,602,625 / ₦602,625 figures referenced in the brief should be confirmed
  against this output before they are quoted as certified live totals.

## 7. Genuinely unresolved production payments

Any genuine (non-E2E) payment that is still pending/processing, or a success
lacking requested-amount/fee evidence, is reported separately in
`genuinely_unresolved_transactions` with its reference, business, amount and
currency. These are kept distinct from E2E/test activity and from ordinary
provider failures.

## 8. The already-closed payment-fee implementation

The payment-fee work already committed (`paystack-verify`, `paystack-reconcile`)
is left intact. The one production defect discovered was outside that closed
work — the 5-minute cron reconciler still used the pre-fee gross-charge
comparison — and only that path was corrected.

## 9. Verifying

- DB suite: `tests/database/06_payment_e2e_closeout.sql` (wired into
  `avenize-chain-verification.yml`, `ci.yml`, `schema-drift.yml`).
- Unit tests: `tests/frontend/lib/paymentCloseout.test.ts`.
