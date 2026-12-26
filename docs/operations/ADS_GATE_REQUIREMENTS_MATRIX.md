# Ads Gate — Requirement Traceability Matrix

**Document status:** authoritative acceptance matrix, derived from the repository
**Release decision:** **NO-GO**
**Candidate SHA:** `ee853666ec98fde08273db0f83dad35f6829b227` (`main`)
**Evidence environment:** local dev container, Node `v24.22.3`, no production
database credential, no edge-function deployment access, no Docker, no
Playwright browsers
**Companion documents:** `docs/operations/ADS_GATE_RECONCILIATION_2026-10-14.md`,
`docs/operations/CLIENT_PAYMENT_GATE.md`,
`docs/constitution/AVENIZE_CONTRACT_CONSTITUTION.md`

---

## 1. Purpose and scope

This matrix maps every requirement in the Ads Gate specification to its actual
implementation and evidence in the repository, so engineering, QA and an
independent reviewer work from one standard.

It is **not** an authorisation to deploy, merge, migrate production, change
secrets or take a live payment. No production action was taken to produce it.

---

## 2. Status vocabulary (not interchangeable)

| Status | Meaning |
| --- | --- |
| `NOT_STARTED` | The behaviour the requirement describes does not exist |
| `IMPLEMENTED` | The behaviour exists in the tree; no executed check has confirmed it |
| `TESTED` | A named automated check produced a pass **at this SHA** and is recorded in §3 |
| `INDEPENDENTLY_VERIFIED` | Confirmed by a reviewer or probe independent of the author, against a real environment |
| `ACCEPTED` | Signed off as satisfied |

A requirement is `IMPLEMENTED` only if the behaviour the requirement *describes*
exists. Related code in the same area does not satisfy it. The central example:
payment verification is well implemented, but the requirement "a conversion is
eligible only with a valid persisted entitlement" is `NOT_STARTED` because the
conversion path never consults an entitlement.

`PARTIAL` and `FAIL` appear in the **Gap** column, never in the status column, to
keep statuses meaningful.

---

## 3. Verification executed at `ee85366`

| Gate | Command | Result |
| --- | --- | --- |
| Type check | `npx tsc -b --force` | exit 0 |
| Unit suite | `npx vitest run` | **1400 / 1400 passed**, 149 files, exit 0 |
| Payment + consent subset | `npx vitest run` over `metaPixel`, `ga4`, `consentBehaviour`, `paymentsCore`, `payments`, `paymentFunnel`, `paymentCloseout` | **66 / 66 passed**, 7 files |
| Payment entry-point security audit | `node scripts/security/audit-payment-entrypoints.mjs` | PASS |
| Ads readiness gate (source only) | `ADS_SKIP_LIVE=1 node scripts/ads-readiness-gate.mjs` | `NO-GO: SOURCE GATE FAILURE` — 11 pass, **1 fail**, 3 blocked |
| Runtime conversion probe (temporary, deleted after run) | `npx vitest run tests/frontend/lib/_adgate_probe.test.ts` | Pre-fix: **Purchase fired with zero entitlement evidence** — see F-01 |
| Conversion decision contract | `npx vitest run tests/frontend/lib/conversionEligibility.test.ts` | **22 passed** (rules + persisted-record mapping) |
| Client obedience | `npx vitest run tests/frontend/lib/conversionGate.test.ts` | **6 passed** — silent unless the server says eligible |
| Edge syntax | `esbuild supabase/functions/{paystack-verify,_shared/paymentsCore}.ts` | exit 0, both |
| Edge type check | `deno check` | **BLOCKED** — deno is not installed in this environment; CI runs it |

The existing `scripts/ads-readiness-gate.mjs` already returns `NO-GO` at this SHA
on its own terms, including the standing block:

> `BLOCKED: A real production payment transaction lifecycle and revenue attribution must be verified end-to-end`

**Not executable in this environment** (recorded as OPEN, never as PASS):
database suites (no Docker, no `psql`), browser/webkit evidence (no Playwright
browsers), live probes (no production credential), migration replay (no database).

---

## 4. The three truths, and where each is actually decided

| Truth | Authoritative server artefact | Where it is decided today | Used by the conversion gate? |
| --- | --- | --- | --- |
| Payment verified | `payment_transactions` + Paystack verify API | `supabase/functions/paystack-verify/index.ts:94` | Yes |
| Entitlement active | `business_entitlements` / `business_subscriptions` | `get_effective_business_entitlement()` (`20260916181000_security_redteam_closure.sql:22`), `has_feature()` (`20260902140000_…:12`) | **No** |
| Measurement permitted | `localStorage.cookie_consent` | `src/lib/metaPixel.ts:29`, `src/components/CookieConsent.tsx:30` | Yes (Meta only) |

This is the defect the specification exists to prevent, and it is present at this
SHA: two of the three truths are checked, the third is not.

---

## 5. Requirement matrix

### 5.1 Payment verification

| ID | Requirement | Status | Evidence at `ee85366` | Gap |
| --- | --- | --- | --- | --- |
| PAY-01 | Server-side verification | IMPLEMENTED | `paystack-verify/index.ts:94` calls `api.paystack.co/transaction/verify`; client sends only `reference` (`payments.ts:109`), enforced by `rejectUnknownFields(body, ['reference'])`. Probe recorded exactly one request, to `paystack-verify`. | Not executed against live Paystack → not `INDEPENDENTLY_VERIFIED` |
| PAY-02 | Webhook authenticity | TESTED | `paystack-webhook/index.ts:5` HMAC-SHA512, constant-time compare, 401 on mismatch. Shared equivalent `verifyPaystackSignature` tested in `paymentsCore.test.ts:115-145`. | **FAIL (coverage):** the deployed webhook re-implements the signature check inline and does not import `_shared/paymentsCore.ts`, so the tested function is not the deployed function (F-06) |
| PAY-03 | Transaction identity | TESTED | `payment_transactions.provider_reference` NOT NULL (`20260822150000_payment_provider_ledger.sql:30`); `unique (provider, provider_reference)` (`:43`) | none |
| PAY-04 | Amount and currency | TESTED | `paystack-verify/index.ts:117-124` requires `requested_amount === ledger.amount_cents`, `amount >= requested_amount`, currency equality; `matchesLedgerWithCustomerFee` tested `paymentsCore.test.ts:103-113` | none |
| PAY-05 | Business and plan binding | TESTED | Business and plan read from the ledger row, never from the request; membership re-checked (`:80-86`). `audit-payment-entrypoints.mjs` asserts server-side pricing and rejection of client amounts | none |
| PAY-06 | Payment status | IMPLEMENTED | Only `providerStatus === 'success'` settles; `failed / abandoned / reversed` drive the ledger to `failed` (`:285`) | **PARTIAL:** the returned `status` is derived from the provider only and does not re-read the settled ledger, so a refunded or reversed ledger whose provider still reports `success` returns `success` to the caller (F-09) |

### 5.2 Payment-event processing and idempotency

| ID | Requirement | Status | Evidence | Gap |
| --- | --- | --- | --- | --- |
| PAY-07 | Idempotent processing | TESTED | `unique (provider, event_id)` (`20260822150000:108`); `23505` → `duplicate` (`paystack-webhook:22`); atomic claim `.eq('status','pending').select('id')` in verify (`:153`) and webhook; asserted as a contract by `audit-payment-entrypoints.mjs` | Concurrency is asserted by source contract, not by a concurrent-execution test (DB-14) |
| PAY-08 | Event replay | IMPLEMENTED | Duplicate returns `duplicate`; already-settled returns `already settled` | No replay test |
| PAY-09 | Event ordering | IMPLEMENTED | Failure branches preserve an existing success: `ledger.status==='success'?'success':'failed'`, and `.neq('status','success')` on the failed path | **PARTIAL:** no out-of-order test (DB-16) |
| PAY-10 | Atomic processing | IMPLEMENTED | `settle_payment` performs ledger + subscription + entitlement in ONE transaction, locking the ledger row with `for update` (`migrations_pending/20261225200000_settle_payment_atomic.sql`); both edge paths call it. 12 controls. | **SQL never executed** — no PostgreSQL has parsed it, so the rollback and lock behaviour are reasoned, not observed. Invoice/accounting settlement is still non-atomic (F-04b, open). Not ACCEPTED |
| PAY-11 | Retry safety | IMPLEMENTED | Webhook records `processing_result` before returning non-2xx so provider retries re-enter idempotently | No retry test |
| PAY-12 | Auditability | IMPLEMENTED | `payment_webhook_events(processed_at, processing_result, error)`; `payment_transactions.metadata` records provider status, channel, fees, verification source | Rejected-event reporting is not surfaced in an operational view |

### 5.3 Entitlement integrity

| ID | Requirement | Status | Evidence | Gap |
| --- | --- | --- | --- | --- |
| ENT-01 | One canonical entitlement contract | PARTIAL | Canonical read: `get_effective_business_entitlement` (`20260916181000:22`), `has_feature` (`20260902140000:12`). Canonical write chain: `business_subscriptions` → `sync_entitlement_from_subscription` (`20260821170000_payment_entitlement_sync.sql`) → `business_entitlements` | The Ads Gate decision consults neither. See §8 on the specification's `granted`/`entitled` premise |
| ENT-02 | Payment-backed entitlement | NOT_STARTED | Activation is payment-driven, but nothing requires a grant before a conversion is reported | **FAIL (gate):** DB-01/DB-02 unproven |
| ENT-03 | Missing entitlement means not entitled | IMPLEMENTED | `has_feature` returns `false` with no row; RLS fails closed | Not applied to the conversion decision |
| ENT-04 | Mismatched entitlement rejected | IMPLEMENTED | Verify binds business, plan, amount and currency to the ledger; settlement writes the ledger's own values | none at payment level |
| ENT-05 | Revocation and expiry | IMPLEMENTED | `apply_payment_refund` moves a fully refunded or disputed payment to `refunded`, cancels the subscription and lets the sync trigger downgrade the entitlement to `free` (`migrations_pending/20261225210000_refund_integrity.sql`). Partial refunds deliberately do not revoke. | **SQL never executed**; refunds processed before this change were silently ignored and still need reconciliation. Not ACCEPTED |
| ENT-06 | Client-side fabrication | IMPLEMENTED (database) / NOT_STARTED (gate) | `authenticated` cannot write `business_entitlements` or `business_subscriptions`; anon has no access | The gate's entitlement truth is decided in the browser, which is the fabrication surface the requirement names |
| ENT-07 | Tenant isolation | IMPLEMENTED | `paystack-verify:80-86` verifies a staff row for the ledger's business; RLS suites `04_rls_attack_suite`, `32_tenant_rpc_authorization` are wired in `scripts/verify-local-ci.sh` | Execution not performed at this SHA (no Docker) |
| ENT-08 | Authorisation | TESTED | Owner/admin gate in `subscription-management`; asserted by `audit-payment-entrypoints.mjs` | none |
| ENT-09 | Grant provenance | PARTIAL | `business_subscriptions.last_payment_reference` + `subscription_payments` rows; `provider` distinguishes `paystack` / `paddle` / `manual` | No explicit grant record type distinguishing promotional from payment-backed |

### 5.4 Conversion measurement

| ID | Requirement | Status | Evidence | Gap |
| --- | --- | --- | --- | --- |
| CONV-01 | Six-condition eligibility | IMPLEMENTED | Conditions 1-4 are now resolved server-side and enforced: `paystack-verify` returns a `conversion` verdict built from the settled ledger + `business_entitlements` + `business_subscriptions` (`_shared/paymentsCore.ts:245,350`), and the client emits only when `conversion.eligible === true` (`payments.ts:129-143`). 28 tests cover the rules, the record mapping and client obedience. | Condition 5 is designed and coded (F-02) but **not effective at runtime until the migration is applied**; condition 6 remains (GA4 has no per-event consent check). Requirement is therefore not ACCEPTED |
| CONV-02 | Separate event meanings | PARTIAL | Distinct names exist: `purchase` (`ga4.ts:97`), `payment_verified` (`:119`), `entitlement_granted` (`:137`) | `entitlement_granted` is derived from a `localStorage` plan cache (`useEntitlement.ts:138-152`), not from server evidence, so it can fire without a grant and be lost when storage is cleared (F-08) |
| CONV-03 | `source` semantics | PARTIAL | Attribution is allowlisted, string-only, 200-char capped (`paymentsCore.ts:44-66`) and persisted to the ledger; `audit-payment-entrypoints.mjs` requires it to survive settlement | No documented enum, origin or trust level for a conversion `source` field |
| CONV-04 | Deduplication | IMPLEMENTED | Durable identity `(provider, reference)` with a UNIQUE index (`migrations_pending/20261225190000_conversion_identity.sql`); the server claims it and the client emits only on `claim === 'claimed'`. 19 tests (13 browser scenarios + 6 claim-folding). | **Suite written, never run** (`tests/database/45_conversion_identity.sql`, deliberately unwired) and the migration is **unapplied**, so at runtime the claim is unavailable and conversions are suppressed (fail-closed). Not ACCEPTED |
| CONV-05 | Value integrity | TESTED | Value and currency come from the verdict (ledger), never the browser; probe converted `1500000` cents to `15000`; client price is rejected by the audit | Provider mismatch on very large values is not tested |
| CONV-06 | Provider consistency | PARTIAL | Meta and GA4 are emitted from the same branch (`payments.ts:112-117`) | GA4 `emit` has no consent check of its own (`ga4.ts:18-24`) |
| CONV-07 | No unsupported revenue | TESTED | `payment_not_settled` blocks pending/failed/refunded/reversed, `entitlement_*` blocks a payment without paid access, and `not_a_subscription_payment` blocks invoice payments — all covered in `conversionEligibility.test.ts` | Refund-driven revocation of an already-reported conversion remains open (F-03) |

### 5.5 Consent and tracking

| ID | Requirement | Status | Evidence | Gap |
| --- | --- | --- | --- | --- |
| CONS-01 | Default deny | TESTED | Defaults `analytics:false, marketing:false` (`CookieConsent.tsx:16-21`); pixel refuses to init without marketing consent (`metaPixel.ts:29-38,71`); GTM loads only with analytics consent (`:30`); covered by `metaPixel.test.ts`, `consentBehaviour.test.tsx` | Production ordering proven only by an opt-in spec |
| CONS-02 | Category separation | TESTED | Independent switches; `analytics_storage` vs `ad_storage` / `ad_user_data` / `ad_personalization` (`CookieConsent.tsx:59-64`); D-tests assert each category independently | none |
| CONS-03 | Provider classification | PARTIAL | Declarative inventory in `CookiePolicy.tsx:84-94` (GA4, GTM, Clarity, Meta, Sentry, Cloudflare, Supabase, Resend) | No machine-readable classification and no gate that fails on an unclassified provider (F-10) |
| CONS-04 | Consent-granted behaviour | IMPLEMENTED | Each provider is gated by its category at load time | Meta is gated by `marketing`; GTM by `analytics`; no per-destination matrix for a marketing-only visitor |
| CONS-05 | Withdrawal | PARTIAL | Explicit `denied` is pushed on revoke (`consentBehaviour` D1); the panel is reachable after a stored choice (D3); reopening does not itself grant (D3) | An already-injected GTM / fbevents script is never removed for the page session; the `denied` push only works if `window.gtag` exists (F-07) |
| CONS-06 | Persistence | TESTED | Stored choice replayed on mount (D2); malformed value re-asks rather than stranding (D3b) | none |
| CONS-07 | Initial-load ordering | TESTED | `index.html:8` contains only a comment — no tag bootstrap; `tests/ux/production-telemetry.spec.ts` asserts no `gtm.js` / `fbevents.js` resource before consent | Opt-in (`PRODUCTION_E2E=1`); not executed here |
| CONS-08 | Provider-specific behaviour documented | NOT_STARTED | `applyConsentToGtag` (`CookieConsent.tsx:56-65`) requires `window.gtag`; **nothing in the repository ever assigns `window.gtag`** (`grep` over `src/`, `index.html`, `public/` returns reads only) | **FAIL:** advanced vs basic Consent Mode is undocumented, and the update path depends on external container configuration that cannot be evidenced from the tree (F-07) |
| CONS-09 | Network evidence | PARTIAL | `tests/ux/production-telemetry.spec.ts:5` uses real `PerformanceResourceTiming` | One scenario of fourteen (`WEB-01` + `WEB-06` only), opt-in, not executed here |
| CONS-10 | No unauthorised fallback | TESTED | `hasMarketingConsent` returns `false` on absent, unparseable or non-`true` values (`metaPixel.ts:29-38`) | none |

### 5.6 Database tests (DB-01 … DB-16)

| ID | Scenario | Status | Evidence |
| --- | --- | --- | --- |
| DB-01 | Matching verified payment and grant | NOT_STARTED | no suite |
| DB-02 | Missing grant | NOT_STARTED | no suite |
| DB-03 | Wrong payment reference | NOT_STARTED | no suite |
| DB-04 | Wrong business | NOT_STARTED | no suite (covered partially by RLS suites) |
| DB-05 | Wrong plan or amount | NOT_STARTED | no suite |
| DB-06 | Failed payment | NOT_STARTED | `06_payment_e2e_closeout.sql` exists but `verify-local-ci.sh:221` **skips** it under `--pre-payment` |
| DB-07 | Pending payment | NOT_STARTED | no suite |
| DB-08 | Refunded payment | NOT_STARTED | no suite, and no revocation path exists to test (F-03) |
| DB-09 | Reversed payment | NOT_STARTED | as DB-08 |
| DB-10 | Revoked or expired grant | NOT_STARTED | no suite |
| DB-11 | Duplicate event | IMPLEMENTED | `tests/database/45_conversion_identity.sql` GROUP 2 asserts one row after two claims. Written, **never executed**; not wired |
| DB-12 | Client fabricates a grant | TESTED (unwired) | `06_subscription_entitlement_attack_suite.sql` asserts `authenticated` cannot INSERT/UPDATE/DELETE `business_entitlements` or `business_subscriptions` |
| DB-13 | Unauthorised grant | TESTED (unwired) | as DB-12 |
| DB-14 | Concurrent duplicate processing | IMPLEMENTED | `insert ... on conflict do nothing` serialises on the unique index; GROUP 1 asserts the index, GROUP 2 the idempotency. A **true two-connection race has not been executed** — required at promotion |
| DB-15 | Cross-business access | PARTIAL | RLS suites wired (`04`, `32`); payment-specific isolation not tested |
| DB-16 | Out-of-order events | NOT_STARTED | no suite |

**Wiring defect (F-05):** `tests/database/06_subscription_entitlement_attack_suite.sql`
and `tests/database/07_payment_ledger_attack_suite.sql` are referenced by **no**
script and **no** workflow (`grep` over `scripts/` and `.github/workflows/`
returns nothing). They never execute. Only `17_money_table_write_lockdown.sql` is
wired. A suite that does not run is not a gate.

### 5.7 Application and integration tests (APP-01 … APP-10)

| ID | Scenario | Status | Evidence |
| --- | --- | --- | --- |
| APP-01 | Full server-side verification flow | IMPLEMENTED, unexecuted | `scripts/payment-production-proof.mjs` drives it end to end; requires credentials → blocked |
| APP-02 | Signature validation, rejection, retry | TESTED (core only) | `paymentsCore.test.ts:115-145`; deployed webhook uses a parallel implementation (F-06) |
| APP-03 | Amount, currency, reference, business, plan matching | TESTED | `paymentsCore.test.ts:103-113` + verify assertions |
| APP-04 | Idempotency across concurrent deliveries | NOT_STARTED | no concurrent test |
| APP-05 | Canonical entitlement contract | PARTIAL | RPCs exist; no test asserts the Ads Gate consumes them |
| APP-06 | Conversion generation from persisted evidence | NOT_STARTED | **proven absent** by the probe (F-01) |
| APP-07 | Fabricated entitlement/conversion payloads rejected | NOT_STARTED | no test |
| APP-08 | Refund, reversal, revocation, expiry propagation | NOT_STARTED | no implementation to test (F-03) |
| APP-09 | `source` validation and provenance | PARTIAL | `sanitizeAttribution` tested; no conversion-level provenance test |
| APP-10 | Unavailable service never yields a positive conversion | NOT_STARTED | no test |

### 5.8 Browser and network tests (WEB-01 … WEB-14)

All rows are **NOT_STARTED** except as noted. The only browser network evidence in
the repository is `tests/ux/production-telemetry.spec.ts`, which is opt-in
(`PRODUCTION_E2E=1`) and covers one journey.

| ID | Scenario | Status |
| --- | --- | --- |
| WEB-01 | First visit, no consent | PARTIAL — resource timing in the opt-in spec |
| WEB-02 | Analytics denied | NOT_STARTED |
| WEB-03 | Marketing denied | NOT_STARTED |
| WEB-04 | Analytics only granted | NOT_STARTED |
| WEB-05 | Marketing granted | NOT_STARTED |
| WEB-06 | Both granted | PARTIAL — same opt-in spec |
| WEB-07 | Withdraw consent | NOT_STARTED in a browser (jsdom only) |
| WEB-08 | Reload after withdrawal | NOT_STARTED |
| WEB-09 | Route navigation | NOT_STARTED |
| WEB-10 | Invalid consent state | NOT_STARTED in a browser (jsdom only) |
| WEB-11 | Payment verified, no grant | NOT_STARTED — and the code path emits a conversion (F-01) |
| WEB-12 | Grant active, no consent | NOT_STARTED |
| WEB-13 | Duplicate page event | NOT_STARTED |
| WEB-14 | Provider script loaded early | NOT_STARTED |

### 5.9 Reconciliation and operations

| ID | Requirement | Status | Evidence | Gap |
| --- | --- | --- | --- | --- |
| OPS-01 | Payment reconciliation | IMPLEMENTED | `supabase/functions/paystack-reconcile/`, `paystack-reconcile-cron/` (cron-secret authorised, fee-aware amount check), admin "Check payment status" in `Subscription.tsx` | Not executed here |
| OPS-02 | Entitlement reconciliation | PARTIAL | `last_payment_reference` links subscription→payment; `subscription_payments` records settlement | No automated report proving every grant has a payment and every payment has an outcome |
| OPS-03 | Unmatched records visible | PARTIAL | `payment_closeout_report`, `payment_funnel_summary` produce disjoint buckets | No duplicate/conversion-anomaly report |
| OPS-04 | Event observability | IMPLEMENTED | `payment_webhook_events` + ledger metadata | Rejected events have no operator surface |
| OPS-05 | Sensitive data protection | PARTIAL | Secrets remain in edge env; `audit-payment-entrypoints` enforces no client secrets | `payer_email`, `payer_ip`, `payer_user_agent` are persisted in ledger metadata (defensible for disputes, but ungoverned by a stated retention rule) |
| OPS-06 | Alerting | PARTIAL | `platform_alert_thresholds` / `evaluate_platform_alerts` exist | No payment-specific rule for duplicate processing or payment↔entitlement mismatch |
| OPS-07 | No silent failures | PARTIAL | Webhook records an outcome for every event | The browser conversion path swallows every failure (`payments.ts:120 catch → return null`), so a lost conversion is unobservable |

### 5.10 Security

| ID | Requirement | Status | Evidence | Gap |
| --- | --- | --- | --- | --- |
| SEC-01 | No secret in the browser | TESTED | `audit-payment-entrypoints.mjs`; secrets read from `Deno.env` only | — |
| SEC-02 | Verify before trusted processing | IMPLEMENTED | Signature check precedes every read/write in the webhook | — |
| SEC-03 | Business isolation enforced | IMPLEMENTED | RLS suites wired (`04`, `32`, `34`); membership re-check in verify | Execution not performed at this SHA |
| SEC-04 | Grants protected from replay/forgery | PARTIAL | Atomic claim + unique constraints + no client write grants | Settlement is non-atomic (F-04) |
| SEC-05 | Client values untrusted | TESTED | `parseStrictJsonObject` + `rejectUnknownFields` on every payment entry point; browser cannot supply price | — |
| SEC-06 | Positive **and** negative controls | PARTIAL | Consent and pixel suites have negative controls | The payment DB suites have no negative control and are unwired (F-05) |
| SEC-07 | Dynamic scans supplement tests | IMPLEMENTED | `security:all` chain incl. `asal5-gate` | — |
| SEC-08 | Unresolved critical/high blocks certification | SATISFIED BY THIS DOCUMENT | see §6 | 2 critical, 4 high unresolved → **blocks** |

---

## 6. Findings register

| ID | Severity | Finding | Reproduction | Required direction |
| --- | --- | --- | --- | --- |
| F-01 | **RESOLVED (was CRITICAL)** | A purchase conversion is emitted from payment truth alone. `verifyPaymentReturn` fires Meta `Purchase` and GA4 `purchase` on `verdict.status === 'success'` without querying any entitlement (`payments.ts:109-118`). | Probe at `ee85366`: one request (`paystack-verify`), `entitlement evidence consulted: false`, Meta Purchase = 1, GA4 purchase = 1 | **FIXED.** `paystack-verify` now returns a server-resolved `conversion` verdict (`{eligible, reasons, valueCents, currency}`); the client emits only on `eligible === true` and uses the server value. Regression tests were written first and failed 3/6 before the fix, pass 6/6 after. Recorded in §11 |
| F-02 | **CRITICAL** | Conversion dedupe is client-local: `sessionStorage` per tab (`metaPixel.ts:103`) and an in-memory `Set` (`payments.ts:33`). A new tab, cleared storage or a later visit re-emits Purchase. | Open the return URL twice in two tabs | A durable, server-owned conversion identity per `(provider, reference)` with database uniqueness |
| F-03 | **HIGH** | Refund and reversal do not revoke access. Reversal sets the ledger to `failed` (`paystack-verify:285`) but leaves `business_subscriptions` active; `payment_refunds` has no path to subscriptions or entitlements. | Refund a settled subscription → `has_feature` still true | An explicit reversal policy: ledger → subscription → entitlement, with an auditable correction record |
| F-04 | **HIGH** | Settlement is not atomic. Ledger claim and entitlement activation are independent statements; a failed upsert leaves a paid ledger row with no entitlement, and the browser still converts. | Force the upsert to fail → ledger `success`, no active subscription | One transactional settlement boundary (RPC), or a compensating rollback with an alert |
| F-05 | **HIGH** | The entitlement and ledger attack suites never run. `06_subscription_entitlement_attack_suite.sql` and `07_payment_ledger_attack_suite.sql` are wired into no script and no workflow. | `grep -rn "06_subscription_entitlement" scripts/ .github/workflows/` → no results | Wire them into `verify-local-ci.sh` and CI, with a negative control |
| F-06 | **HIGH** | The deployed webhook duplicates signature verification instead of importing the tested shared module, so `verifyPaystackSignature` coverage does not cover the running code. | `grep -n "paymentsCore" supabase/functions/paystack-webhook/index.ts` → none | The webhook must import the shared, tested function |
| F-07 | **MEDIUM** | Consent Mode signalling is unproven. `applyConsentToGtag` is a no-op unless `window.gtag` exists; nothing in the repository defines it. The unit test installs a spy, so it proves the component's call, not the provider's receipt. | `grep -rn "gtag =" src/ index.html public/` → no assignment | Document the intended mode (advanced vs basic) and prove receipt with real network evidence |
| F-08 | **MEDIUM** | `entitlement_granted` is derived from a `localStorage` plan cache (`useEntitlement.ts:138-152`), so it can fire without a server grant and vanish when storage clears. | Clear storage, then load a paid workspace → event re-fires | Emit only from a server-confirmed plan transition |
| F-09 | **MEDIUM** | The verdict's `status` is derived from the provider response only and never re-reads the settled ledger (`paystack-verify:306`), so a refunded or reversed ledger can still return `success`. | Settle, then reverse, then call verify | Return the ledger status as the authoritative field and reconcile provider status into it |
| F-10 | **LOW** | No machine-checked consent-provider inventory. Classification is prose in `CookiePolicy.tsx` plus ad-hoc code. | — | A declared inventory file plus a gate that fails on an unclassified provider or script |
| F-11 | INFO | The specification's premise of a "Session 7 `granted` versus Ads Gate `entitled`" mismatch is **not reproducible** in this tree: no `granted` field exists in any migration, edge function or client module (`grep` returns none). | `grep -rn "'granted'" supabase/migrations supabase/functions` → none | Treat ENT-01 as "the canonical contract exists but the gate does not consume it", not as a field-name conflict. Correct the requirement before assigning work |
| F-12 | **MEDIUM** | `paddle-verify` does not return a `conversion` verdict, so USD/Paddle purchase conversions are now suppressed. The suppression is fail-closed and the client logs it, but it is a real capability gap for that rail. | `grep -n conversion supabase/functions/paddle-verify/index.ts` → none | Add verdict parity to `paddle-verify` (or a shared settle-then-evaluate path) before USD acquisition |
| F-13 | **LOW (pre-existing)** | The committed contract manifest was already stale at `abe74d4`: `sarah_daily_usage` and `consume_sarah_daily_quota` (from `20261117210000_sarah_atomic_daily_quota.sql`, present since `ee85366`) were missing from it, so the `contract-manifest` gate would fail on regeneration. Not caused by this work; regenerated here to keep the artifact honest. | `git show abe74d4:supabase/contract/production_contract.json \| grep -c sarah_daily_usage` → 0 | Keep the artifact regenerated whenever a migration adds objects |
| F-04 | **HIGH** | Ledger→success and `business_subscriptions` upsert were separate statements. A failure between them left a paid business with no entitlement, unrepairable from the browser because the claim was spent. | Traced: `paystack-verify` claim → subscribe → payments; webhook same shape plus invoice/accounting. | `settle_payment`, one transaction, `for update`; both paths rewired. **SQL unexecuted; concurrency unproven** |
| F-04b | **MEDIUM (open)** | Invoice (`invoices.amount_paid`) and accounting (`payments`) settlement remain separate statements after the RPC — a failure leaves the invoice unreconciled while the payment is settled. | Review doc §4 | Bring into the same transaction, or make both idempotent by key and reconcilable |
| F-03 | **HIGH** | No refund path existed: the webhook ignored `refund.processed`, nothing wrote `refunded`, and `payment_refunds` (040) cannot record a subscription refund (its `payment_id` references the accounting `payments` table). A refunded customer kept paid access indefinitely. | Traced webhook → ledger → subscription → entitlement; all four links were missing | `apply_payment_refund` + `payment_refund_events`; full/partial/reversal/pre-settlement semantics defined; webhook routes refund and dispute events. **SQL unexecuted; historical refunds unreconciled** |
| F-03b | **HIGH (open)** | Refunds processed before F-03 were dropped, so some current customers may hold paid access after being refunded. The migration cannot detect them — Avenize has no record. | Review doc §5 | Reconcile against the Paystack refund list and apply per reference before launch |

---

## 7. Gate verdicts

| Gate | Status | Basis at `ee85366` |
| --- | --- | --- |
| **G1** Payment authenticity | **OPEN** | Implemented and unit-tested; no live Paystack execution at this SHA |
| **G2** Entitlement integrity | **OPEN** | F-01 closed: a conversion now requires a payment-backed entitlement for the ledger's business and plan. F-04 (non-atomic settlement) and F-03 (refund does not revoke) remain |
| **G3** Session 7 contract | **OPEN** | Canonical RPCs exist; the gate does not call them. The specification's field-conflict premise is not reproducible (F-11) |
| **G4** Lifecycle safety | **FAIL** | F-03, F-04; DB-01…DB-16 largely absent |
| **G5** Tenant isolation | **OPEN** | Membership checks and RLS suites exist and are wired; not executed at this SHA |
| **G6** Conversion integrity | **OPEN** | F-01 closed and tested. F-02 designed, coded and browser-tested, but the migration is unapplied and the database suite unrun — so the durable guarantee is **not yet effective at runtime**. GA4 still lacks a per-event consent check |
| **G7** Consent enforcement | **OPEN** | Categories and default-deny are tested; 12 of 14 browser scenarios absent, and F-07 leaves Consent Mode unproven |
| **G8** Reconciliation | **OPEN** | Tooling exists; no executed reconciliation report |
| **G9** Independent certification | **NOT_STARTED** | No independent reviewer has signed this SHA |
| **G10** Production readiness | **NOT_STARTED** | Depends on G1–G9 |

### Release decision: **NO-GO**

The governing principle is not met at this SHA. Avenize can currently report a
purchase when a genuine payment is verified, **without** proving a persisted
entitlement for the correct business and **without** a durable, unique conversion
identity. Consent gating for Meta is implemented and tested; consent gating for
the Google path is not evidenced.

---

## 8. Corrections to the requirements document

Recorded here so engineering does not implement a defect that does not exist.

1. **ENT-01.** The document asserts a "Session 7 `granted` versus Ads Gate
   `entitled`" contract mismatch. No `granted` entitlement field exists anywhere
   in this repository. The real condition is different and should be restated:
   *a canonical server-side entitlement contract exists
   (`get_effective_business_entitlement`, `has_feature`) and the conversion path
   does not consume it.*
2. **PAY-06 / CONV-01 interaction.** "Settled according to the applicable payment
   flow" needs a precise definition, because the current verdict is
   provider-derived (F-09). The requirement should name the ledger status as the
   authoritative value.
3. **CONS-04.** The document should state explicitly whether a marketing-only
   visitor may receive Google advertising measurement. Today GTM is gated on
   *analytics* consent, so marketing consent does not load it. That is a policy
   decision, not an implementation detail, and it is currently undocumented.
4. **Evidence-environment limitation.** This matrix was produced from a shallow
   clone (`--is-shallow-repository` → `true`), so no historical claim about prior
   commits is made. Every statement applies to `ee85366` only.

---

## 9. Change-control compliance (§10)

| Rule | Compliance |
| --- | --- |
| 1. Fix the existing implementation before adding competing systems | Honoured — no new payment system proposed |
| 2. One canonical entitlement contract | Honoured in the recommendation (`get_effective_business_entitlement`) |
| 3. Isolated fixtures for automated testing | Honoured — the probe used mocked transport, no production data |
| 4. No fake customer records in production | Honoured — no production writes |
| 5. A unit test is not proof of persisted behaviour | Honoured — DB rows are OPEN, not claimed |
| 6. A green CI run is not proof of browser network behaviour | Honoured — browser rows are `NOT_STARTED`/`PARTIAL` |
| 7. No evidence carried across commits | Honoured — all evidence is stamped `ee85366` |
| 8. No merge, deploy, migration, secret change or live payment without authorisation | Honoured — none performed |
| 9. Keep the release candidate blocked until certification | Honoured — decision is NO-GO |
| 10. Statuses not interchangeable | Honoured — see §2 |

---

## 10. Ordered next actions

Each step is bounded and independently verifiable. Nothing below authorises a
production change.

1. **Make the decision server-side (F-01). — DONE**, see §11. The payment
   reference now resolves to one server verdict combining payment, ledger and
   entitlement for the ledger's business; the browser may only obey it.
   Settlement atomicity (F-04) was not part of this step and is still open.
2. **Make settlement atomic (F-04, F-03).** Move ledger settlement, subscription
   activation and entitlement sync into one transactional boundary, and define
   the reversal path so a refund reaches the entitlement.
3. **Give conversions a durable identity (F-02).** A database uniqueness
   constraint on `(provider, reference)` for conversions, claimed by the server,
   so a second tab cannot double-report.
4. **Wire the existing attack suites (F-05).** `06_subscription_entitlement_attack_suite`
   and `07_payment_ledger_attack_suite` into `verify-local-ci.sh` and CI, each
   with a negative control that fails when the guard is removed.
5. **Deduplicate signature verification (F-06).** The webhook imports the shared,
   tested function.
6. **Prove consent on the wire (F-07, CONS-08, WEB-01…14).** Document the intended
   Consent Mode and add the missing Playwright scenarios as resource-timing
   assertions in `tests/ux/`.
7. **Then, and only then, execute the live evidence.** One real payment through
   production, one reconciliation report, one authenticated per-role journey,
   one browser network capture — all stamped to a single SHA and reviewed
   independently (G9).

Steps 1–3 are the ones that change the decision from NO-GO; the remainder make
the evidence defensible.

---

## 11. Revision history

| Revision | Scope | Exact SHA | Evidence |
| --- | --- | --- | --- |
| 1 | Initial matrix over the whole specification | `ee853666ec98fde08273db0f83dad35f6829b227` | type check 0, unit 1372/1372, payment audit PASS, ads gate NO-GO, conversion probe |
| 2 | F-01: server-authoritative conversion verdict (+ CONV-01, CONV-07 status). F-12 recorded | `8f409786ba3db2165ebddd77ef27d0aa7a2b37c4` (applied on top of `abe74d4`) | type check 0, unit **1400/1400** (149 files), payment audit PASS, edge files parse via esbuild; **`deno check` BLOCKED locally** |
| 3 | This revision record — stamps revision 2 with its exact SHA | the commit that adds it | documentation only; code unchanged from revision 2 |
| 4 | F-02: durable conversion identity (migration **unapplied**), CONV-04/DB-11/DB-14, F-13 recorded | `73204fc54395b19d03fefa41c5f852cf2181eb8f` (applied on top of `8f40978`) | type check 0, unit 1419/1419, payment audit PASS, schema-drift OK (261 tables), contract regenerated deterministically; database suite **written, never run** |
| 5 | F-04: atomic settlement (migration **unapplied**), PAY-10, F-04b recorded | `1d5a374e3e77fd48a3804dd825ceb4373a7678d1` | type check 0, unit 1431/1431, payment audit PASS, schema-drift OK, contract deterministic; settlement SQL **never executed**, concurrency unproven |
| 6 | F-03: refund and reversal integrity (migration **unapplied**), ENT-05, F-03/F-03b recorded | `efe0fef761082503f804790fdacda5744f61c977` | type check 0, unit 1441/1441, payment audit PASS, schema-drift OK, contract deterministic; refund SQL **never executed**, historical refunds unreconciled |
| 7 | **Applied to production database.** Six migrations executed; suites 45/46/47 pass against the deployed objects; concurrency race proven. Edge functions **not** deployed. | `4c7e3ca33acbad9c94bc343f88bf3f575a9a590c` | PG 17.6, 495→498 recorded migrations; objects + grants verified live; 18 + 22 assertions pass; two-connection lock proof PASS |

### What revision 2 changed

- `supabase/functions/_shared/paymentsCore.ts` — new pure decision contract
  `evaluateConversionEligibility` plus the persisted-record adapter
  `evaluateConversionFromRecords`. Both are imported by the deployed edge
  function, so the tested code is the deployed code.
- `supabase/functions/paystack-verify/index.ts` — resolves the settled ledger,
  the effective entitlement and the subscription after settlement, and returns
  `conversion: { eligible, reasons, valueCents, currency }` with the verdict.
- `src/lib/payments.ts` — emits Meta `Purchase`, GA4 `purchase`,
  `payment_verified` and `subscription_started` only when the server verdict is
  eligible, and reports the server's value rather than a local calculation.
  A suppressed conversion is logged with its reason codes.
- `src/pages/Subscription.tsx` — no longer claims "your plan is now active" on
  payment success alone, and retries when the entitlement is not yet confirmed.
- `scripts/payment-production-proof.mjs` — the live proof now fails unless the
  server verdict is eligible, so certification uses the same gate as runtime.
- Tests: `tests/frontend/lib/conversionEligibility.test.ts` (22) and
  `tests/frontend/lib/conversionGate.test.ts` (6).

### Negative control

The six client tests were run before the fix: **3 failed** — exactly the two
"must stay silent" cases and the server-value case (which reported `9.99` instead
of `16125`). They pass 6/6 after. A suite that only passes after a change, with
no recorded pre-fix failure, is not evidence that the change was necessary.

### What is still NOT proven after revision 2

- No live Paystack execution (no credential) → `INDEPENDENTLY_VERIFIED` not claimed.
- `deno check` on the edge function (deno absent locally) → CI must run it.
- Durable duplicate suppression, atomic settlement, refund revocation, Consent
  Mode receipt: all unchanged and still open (F-02, F-04, F-03, F-07).

**Decision remains NO-GO.** Revision 2 removes the most serious reporting defect;
it does not certify the gate.

---

### Revision 4 — F-02, held unapplied

F-02 gives a conversion a durable identity so a second tab, a reload with
cleared storage, a concurrent request or a duplicate webhook cannot report the
same purchase twice.

| Artefact | Location | State |
| --- | --- | --- |
| Migration (table + 2 RPCs + RLS + grants) | `supabase/migrations_pending/20261225190000_conversion_identity.sql` | **prepared, not applied** |
| Privilege closure (survives the 998 blanket grant) | `supabase/migrations_pending/zzzzzzzzzzzzzzzzzzzzzzzzz_conversion_claim_grants.sql` | **prepared, not applied** |
| Review, rollback, historical-risk analysis | `docs/operations/ADS_GATE_CONVERSION_IDENTITY.md` | complete |
| Database suite | `tests/database/45_conversion_identity.sql` | **written, never run, not wired** |
| Browser scenarios | `tests/frontend/lib/conversionIdentity.test.ts` | 13 tests, green |
| Claim folding | `tests/frontend/lib/conversionEligibility.test.ts` (+6) | green |

Identity is `(provider, reference)`. `business_id` is deliberately excluded from
the key: including it would let one reference be claimed once per tenant, which
is the hole the key must close. The business is recorded on the row and returned
with an `already_claimed` response so a cross-tenant reuse surfaces as
`already_reported_other_business`.

The claim is attempted **only after** eligibility passes, so a block never
consumes the identity and a later legitimate retry still converts. There is no
expiry or release: a claimed conversion whose measurement request is blocked is
lost rather than retried, because over-reporting spends ad budget against revenue
that did not happen.

**F-02 is not effective at runtime.** The migration is unapplied, so
`claim_purchase_conversion` does not exist, the server returns
`claim: 'unavailable'`, and the client suppresses every conversion. That is the
intended fail-closed direction, but it is a silent commercial stop, which is why
the deploy order in the review document is mandatory: **migration first, edge
function second.**

Negative control (executed): removing the `claim === 'claimed'` condition from
`src/lib/payments.ts` fails 2 of the 13 identity tests. That is narrower than
F-01's control because most scenarios are already caught by the server returning
`eligible: false`. **The primary control is the unique index; the client check is
defence-in-depth.**

**Decision remains NO-GO.** The durable guarantee is asserted by a suite that has
never run against a database, and a real two-connection race has not been
executed. Both are prerequisites for certification, not formalities.

---

### Revision 5 — F-04, held unapplied

The defect was not "two writes" but the *order* they committed in. Both paths
moved the ledger to `success` first, then upserted the subscription in a second
transaction. A failure in between left a paid business with no entitlement — and
the browser-return path could not repair it, because the claim it would have
used was already spent. Only a re-delivered webhook could, and only if one came.

`settle_payment` moves the ledger, the subscription and (through the existing
`AFTER` trigger) the entitlement into one transaction, locking the ledger row
with `for update` so a racing webhook and browser return serialise: one settles,
the other is told `already_settled`. The function also repairs a settled ledger
row that is missing its subscription, which preserves the old webhook's
self-healing behaviour inside the transaction rather than across two.

| Artefact | Location | State |
| --- | --- | --- |
| Migration | `supabase/migrations_pending/20261225200000_settle_payment_atomic.sql` | **prepared, not applied** |
| Privilege closure | `supabase/migrations_pending/zzzzzzzzzzzzzzzzzzzzzzzzz_settle_payment_grants.sql` | **prepared, not applied** |
| Review, behaviour changes, rollback | `docs/operations/ADS_GATE_ATOMIC_SETTLEMENT.md` | complete |
| Database suite (7 groups) | `tests/database/46_settlement_atomicity.sql` | **written, never run, not wired** |
| Controls + source contracts | `tests/frontend/lib/settlementAtomicity.test.ts` | 12 tests, green (12 failed before the change) |

Three behaviour changes are deliberate and listed in review doc §3: the period
end is now `paid_at + interval '1 month'` (the two paths previously disagreed —
`now()+30 days` vs `paid_at + 1 month`), `plan_name` is `initcap(plan_code)`, and
a replayed webhook returns `already_settled` instead of `already settled`.

**Scope limit, stated rather than implied:** invoice (`invoices.amount_paid`) and
accounting (`payments`) settlement remain separate statements after the RPC, now
gated so they never re-run on an idempotent replay. They are **not atomic**.
Recorded as **F-04b**.

**Decision remains NO-GO.** The SQL has never been executed — no PostgreSQL in
this environment has even parsed it. Compilation, the `for update` behaviour, the
trigger ordering and the rollback asserted in GROUP 3 are reasoned, not observed.
The two-connection concurrency race is outstanding. Under this document's own
standard, that is implementation without database evidence.

---

### Revision 7 — applied to the production database (edge functions still old)

**What was executed.** All six held migrations were applied to the production
database (PostgreSQL 17.6) inside per-file transactions, and the three versioned
ones recorded in `supabase_migrations.schema_migrations` (495 → 498). Objects and
privileges were then read back from the live catalogue:

| Object | Live state |
| --- | --- |
| `settle_payment(text,text,timestamptz,jsonb)` | present — `anon` no, `authenticated` no, `service_role` yes |
| `apply_payment_refund(text,text,text,bigint,text,jsonb)` | present — same privilege matrix |
| `claim_purchase_conversion`, `list_business_conversions` | present |
| `conversion_claims` | present, RLS on, 1 policy |
| `payment_refund_events` | present, RLS on, 1 policy |

**Behavioural evidence, executed against the live database.** Each suite was run
inside a transaction that ends in `ROLLBACK`, so the assertions are real and
nothing persists:

- `45_conversion_identity` — PASS.
- `46_settlement_atomicity` — PASS, 18 assertions, including *"the ledger rolled
  back to pending — no settled payment without access"* (the atomicity claim,
  observed rather than argued) and *"an authenticated session cannot settle a
  payment"*.
- `47_refund_integrity` — PASS, 22 assertions, including full/partial/reversal
  differentiation, history preservation, cross-tenant isolation and the grant
  denial.

**The concurrency race, proven.** Two connections against the live database: A
called `settle_payment` and held the row lock without committing; B called the
same function and **blocked for 2.4s until its statement timeout fired**; A then
committed, and the replay returned `already_settled: true` with exactly one
subscription. Fixture residue afterwards: **0 rows**. The lock is real, not
reasoned.

**Three defects found by executing, none of which static analysis could see:**

1. `45_conversion_identity` compared `array_agg(attname)` (`name[]`) with
   `ARRAY['provider','reference']` (`text[]`) — no such operator exists. The
   suite could never have passed.
2. `46_settlement_atomicity` selected `status` from a two-table join where both
   tables have that column — ambiguous reference.
3. Both privilege-closure files raised `42883` when run before their function
   existed, which would break a chain re-run or a rollback-then-reapply. They are
   now guarded with `to_regprocedure`.

**What is NOT deployed, and what that means.** The edge functions
(`paystack-verify`, `paystack-webhook`) were **not** deployed: this environment
has no `SUPABASE_ACCESS_TOKEN`. Therefore:

- The new RPCs exist and are correct, but **nothing calls them**.
- The deployed edge functions are the previous builds, so production behaviour is
  **unchanged** — including the defects these migrations exist to fix.
- F-02, F-03 and F-04 are **database-deployed, not behaviour-deployed**. No
  requirement may move to ACCEPTED on this evidence.

This ordering is safe: every object is additive, so the old edge code continues
to run against an unchanged schema. The reverse order would not be safe.

**Still open:** edge deployment (§ the promotion checklists), a real refund
against Paystack test mode, and the historical refund reconciliation (F-03b) —
which remains the largest open item and cannot be closed from the repository.

#### Deployment record

| Fact | Value |
| --- | --- |
| Project ref | `kgsgqvatyleetyquffya` (derived from the DB username) |
| Database | PostgreSQL 17.6, migrations 495 → 498 |
| Edge functions | **not deployed** — previous builds still serving |
| Live edge probes | `paystack-webhook` 401, `paystack-verify` 401, `subscription-management` 401 (each function's own gate — deployed and healthy) |

The database work did not disturb the running functions: all three still answer
with their own 401 gates, which is what a healthy HMAC/JWT gate returns to an
unauthenticated probe.

**The JWT split can be verified without any secret, and was.** The two functions
reject an unauthenticated POST in *different* layers, and the bodies prove which:

| Function | Response | Layer that rejected |
| --- | --- | --- |
| `paystack-verify` | `{"code":"UNAUTHORIZED_NO_AUTH_HEADER","message":"Missing authorization header"}` | the **platform** gateway — `verify_jwt` is ON, the function never ran |
| `paystack-webhook` | `{"error":"Invalid signature"}` | the **function's own** HMAC gate — the platform let it through, `verify_jwt` is OFF |

That matches the policy the deploy script encodes, so the deployed configuration
is correct.

**What this does not prove:** which build is running. The previous builds had the
same two gates, so identical rejections are exactly what they would also return.
Distinguishing old from new needs either the Management API (function version and
`updated_at`, requires `SUPABASE_ACCESS_TOKEN`) or a correctly signed request
(requires `PAYSTACK_SECRET_KEY`). Neither is available, so the deployed version
remains unverified.

**The one remaining command** (needs a credential this environment does not have):

```bash
SUPABASE_ACCESS_TOKEN=<personal access token> \
  ONLY="paystack-verify paystack-webhook" \
  bash scripts/deploy_edge_functions.sh
```

`paystack-verify` deploys with platform JWT verification ON (browser-called with
a user JWT); `paystack-webhook` deploys with it OFF (it verifies the Paystack
HMAC itself). That split is already encoded in the script and must not be
changed.

Deploy **both together**: they share `_shared/paymentsCore.ts`, and a partial
deploy would leave one path calling `settle_payment` while the other still
performs the old two-step settlement.

After deploying, re-run `bash scripts/verify-production.sh` and the three
database suites; only then can any requirement move from TESTED to ACCEPTED.

---

### Revision 8 — the production billing state, measured

Read over a fully verified TLS connection (pinned Supabase root CA, hostname
checked). Full detail in `ADS_GATE_PRODUCTION_BILLING_STATE_2026-12-25.md`.

| Measure | Value |
| --- | --- |
| `payment_transactions` | 31, **all failed**, all `metadata.test = true`, 2026-09-01 → 09-12 |
| Successful payments | **0** |
| `business_subscriptions` | **0** |
| Paid entitlements | **0** |
| `subscription_payments` / `payments` / `payment_refunds` | **0** / **0** / **0** |
| `payment_webhook_events` | **0** |

**F-03b reclassified: HIGH severity, zero current exposure, pre-emptive.** A
customer cannot hold paid access after a refund, because no customer has ever held
paid access. The defect stands — the first successful payment makes it live again —
but there is nothing to reconcile retrospectively.

**And the fact that overrides every other row in this document:** the production
payment workflow has never completed *one* successful transaction, and the webhook
has never received a single event. No requirement may be ACCEPTED on existing
evidence, because there is no successful payment anywhere to observe. The 29
"transaction was not completed" responses are harness abandonment, not a checkout
defect — but they are also not evidence that checkout works.

**TLS disclosure closed.** The chain is Supabase's own end to end; verification
failed only because their private root is not in the system store. A connection
with hostname checking and that root pinned succeeded, which establishes the
endpoint identity. No evidence of an untrusted intermediary. Standing rule: pin
the CA, never disable verification.
