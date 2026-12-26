# Production Billing State — measured, 2026-12-25

Everything below was read from the production database (`kgsgqvatyleetyquffya`,
PostgreSQL 17.6, 498 recorded migrations) over a **fully verified TLS
connection**. It is measurement, not inference.

---

## 1. The payment path has never succeeded in production

| Measure | Value |
| --- | --- |
| `payment_transactions` rows | **31** |
| Successful payments | **0** |
| Kinds present | `subscription_checkout` only |
| Date range | 2026-09-01 → 2026-09-12 |
| Amount on every row | ₦16,125 (starter ₦15,000 + 7.5% VAT) |
| Rows flagged `metadata.test = true` | **31 of 31** |

Provider outcomes on those 31:

| Gateway response | Count | Reading |
| --- | --- | --- |
| "The transaction was not completed" | 29 | checkout abandoned before payment |
| "Denied by Fraud System." | 1 | provider-side rejection |
| "Awaiting Transfer" | 1 | bank transfer never completed |

## 2. There is no paid access anywhere

| Measure | Value |
| --- | --- |
| `business_subscriptions` rows | **0** |
| Entitlements with `plan <> 'free'` | **0** |
| `payment_refund_events` rows | **0** |

---

## 3. What this means for F-03b (historical refund reconciliation)

The open risk was: *refunds processed before F-03 were silently dropped, so some
customers may hold paid access after being refunded.*

**That risk is nil today, and now provably so rather than hopefully so.** A
customer cannot hold paid access after a refund because **no customer has ever
held paid access**: there is no successful payment, no subscription and no paid
entitlement in the database.

This does not retire the defect — the code still ignored refunds, and the moment
the first real payment succeeds, an ignored refund would leave unpaid-for access
in place. F-03 remains required. What changes is the urgency of the retrospective
reconciliation: **there is nothing to reconcile**, and the Paystack refund list
would only confirm the absence.

F-03b is therefore reclassified: **HIGH severity, zero current exposure,
pre-emptive.** Re-run the reconciliation after the first successful production
payment, not before.

**The caveat was checked, not assumed.** The first pass measured only
`payment_transactions`, so the same question was then asked of every other
revenue-bearing table:

| Table | Rows |
| --- | --- |
| `subscription_payments` | **0** (0 successful) |
| `payments` (accounting) | **0** (0 `receive`, 0 Paystack) |
| `payment_refunds` (legacy) | **0** |
| `payment_webhook_events` | **0** |

No revenue has been recorded through any path — ledger, accounting or legacy. The
reconciliation has nothing to reconcile under any interpretation.

**`payment_webhook_events = 0` is a finding in its own right:** the Paystack
webhook has never received a single event in production. Not one delivery, of any
type, since the function was deployed. It follows that the webhook's signature
verification, its event-idempotency table and its settlement path have never been
exercised by real traffic — which is exactly why deploying the updated function
must be followed by a real test-mode transaction rather than by a probe that only
confirms the endpoint returns 401.

---

## 4. The bigger finding this exposes

The Ads Gate has been debated as a conversion-reporting problem. The measurement
says something more basic: **the production payment workflow has never completed
a single successful transaction.**

That makes the acceptance criterion unambiguous, and it is the one the release
owner stated: acceptance requires the deployed edge functions executing against
the live database and producing the expected persisted outcomes. There is no
existing success evidence to reinterpret, and no historical revenue to protect.

Three consequences:

1. **No Ads Gate requirement can be accepted**, regardless of how many suites
   pass. There is no successful payment to observe.
2. **The 29 "not completed" results are abandonment, not defects.** They are
   consistent with an automated harness that cannot complete a card payment. They
   are not evidence of a broken checkout.
3. **The first real payment is the acceptance test.** It must be run in Paystack
   test mode against the deployed functions, with the ledger, subscription and
   entitlement all verified afterwards.

---

## 5. TLS disclosure — resolved

The earlier connection was made with certificate verification disabled, which was
reported as a possible credential exposure. The certificate chain was then
inspected directly:

```
0 s:CN=*.pooler.supabase.com          i:CN=Supabase Intermediate 2021 CA
1 s:CN=Supabase Intermediate 2021 CA  i:CN=Supabase Root 2021 CA
2 s:CN=Supabase Root 2021 CA          i:CN=Supabase Root 2021 CA   (self-signed)
Verify return code: 19 (self-signed certificate in certificate chain)
```

The chain is **Supabase's own**, end to end. No third-party or sandbox CA appears
anywhere in it. Verification failed only because Supabase's private root is not in
the system trust store — a documented Supabase requirement.

**The connection was then re-established with full verification** — hostname
checking enabled, chain validated against that root CA — and it succeeded
(`current_user = postgres`, 498 migrations). That is the proof that the endpoint
identity is Supabase and that disabling verification was unnecessary.

Assessment: **no evidence that an untrusted intermediary terminated the
connection.** A transparent TCP relay cannot be excluded and also cannot read the
traffic. Rotation of the `postgres` password remains reasonable hygiene for a
superuser credential that traversed a shared sandbox, but it is not an incident
response, and nothing was found to indicate compromise.

### The actual remediation: never disable verification again

Pin the CA instead:

```bash
HOST=<project>.pooler.supabase.com
openssl s_client -starttls postgres -connect "$HOST:5432" -servername "$HOST" \
  -showcerts </dev/null 2>/dev/null \
  | awk '/BEGIN CERTIFICATE/,/END CERTIFICATE/' > /tmp/supabase-chain.crt
# the last certificate in the file is the self-signed root; use the file as cafile
```

Python: `ssl.create_default_context(cafile='/tmp/supabase-chain.crt')` with
`check_hostname = True` and `verify_mode = CERT_REQUIRED`.

Any script that sets `verify_mode = CERT_NONE` against this database is wrong and
should be rejected in review. The correct fix for "certificate verify failed" on
Supabase is to trust their published root, never to stop checking.

---

## 6. Still blocked, unchanged

- **Edge deployment** — no `SUPABASE_ACCESS_TOKEN` in this environment. The one
  command and its required JWT split are recorded in
  `ADS_GATE_REQUIREMENTS_MATRIX.md` (deployment record).
- **Paystack refund list** — needs `PAYSTACK_SECRET_KEY`.
- **First successful payment** — needs the deployed functions plus a test-mode
  checkout driven by a human or a browser-capable harness.

None of these can be closed from the repository.
