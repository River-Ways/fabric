# Avenize Ads Readiness

## Source funnel contract

The public-to-revenue funnel is instrumented across the canonical journey:

`PageView → StartOnboarding → PreSignupComplete → signup_started → sign_up → business_created → onboarding_complete → workspace_activated → begin_checkout → verified purchase → subscription_started`

Attribution is persisted with first-touch and last-touch UTM/referrer data. The checkout edge function receives that attribution and writes it to the payment ledger metadata used by the `attribution_revenue` RPC.

### Event ownership

| Milestone | Source boundary |
| --- | --- |
| PageView | Public marketing, pricing, signup and checkout-return surfaces |
| StartOnboarding | Marketing CTA opens the pre-signup flow |
| PreSignupComplete | Three-step pre-signup handoff |
| signup_started | Signup surface mounted |
| sign_up | Successful email signup or new OAuth signup |
| business_created | Canonical `create_business_and_owner` success |
| onboarding_complete | Canonical business setup completion |
| workspace_activated | First meaningful authenticated module visit |
| begin_checkout | Pricing checkout initiation |
| Purchase | Server-verified successful payment only |
| subscription_started | Server-verified subscription payment only |

Analytics is best-effort and never blocks account creation, onboarding, payment or workspace use.

## Remaining live gates

Source instrumentation does not certify the external systems. Before paid acquisition is released, verify:

1. Cloudflare Worker/custom-domain production attachment and live smoke checks.
2. Authenticated production signup → business creation → first workspace use.
3. Paystack checkout → provider verification → ledger → subscription entitlement → email.
4. A real successful payment producing one Purchase event and one attributed revenue record.
5. Meta Pixel / GA4 configuration with the production measurement IDs and consent/privacy posture.
6. Full production E2E with real credentials and a controlled test payment.
7. Native store billing and final platform submission gates before exposing paid subscriptions inside native builds.

No routine source change should auto-deploy to production; the controlled Cloudflare promotion workflow remains the production release boundary.

## Execution checkpoint — 2026-12-29 19:35 WAT

**Authoritative integration:** PR #1164 — `integration/avenize-master-workstream-20261228`.
**Observed prior exact head:** `299e349fc447180284bf1f9d001e27508771dfc6`.
**Current disposition:** Draft / NO-GO. The following corrections have been committed after that observed run; they are implementation evidence only until exact-head workflows finish.

### Exact-head failure diagnosis and source corrections

| Finding on `299e349` | Correction | Status |
|---|---|---|
| Fresh migration replay failed because the legacy `payments` table had no status CHECK: the old `CREATE TABLE IF NOT EXISTS` in migration 040 did not alter the earlier table created by migration 010. | Added a forward-only 97-z-prefix migration installing and validating the canonical `payments_status_check` values before final provider closure. Validation fails closed; no historical status is rewritten. | Implemented; replay pending |
| Deno typecheck failed because Paystack webhook `data.paid_at` is `unknown`. | Added runtime type/date validation before converting to ISO; malformed values are marked failed and rejected. | Implemented; typecheck pending |
| Unit test expected obsolete `pendingClaim` / `processingClaim` logic in `paystack-verify`, while the current implementation uses atomic `settle_provider_payment`. | Updated the contract test to assert the atomic RPC/event ID/error path and reject the retired claim identifiers. | Implemented; unit suite pending |
| Contract-manifest check reported the new `settle_provider_payment` RPC absent from generated artifacts. | Generator output must be regenerated, reviewed for classification/signature integrity, and committed; do not hand-edit generated artifacts or accept unreviewed diffs. | Open |

### Exact-head checks observed on `299e349`

- Passed: Type Check, Lint, UX Gate, UI/UX Constitution, Design Constitution, Localization, Agent Harness, Capability Foundation, Schema Drift, Dead UI, Shadowed Columns, pricing constitution.
- Failed: clean migration apply, Edge Functions Type Check, Unit Tests, contract-manifest, operationalization migration replay, CodeQL, ASAL-5 production probe, acquisition readiness.
- Vercel `fabric` check: failed solely with the Hobby daily deployment-rate limit (retry after 24 hours). No paid upgrade was attempted.
- ASAL-5 production header inspection: BLOCKED by Cloudflare Managed Challenge HTTP 403 on `avenize.com/`, `avenize.com/security`, and `app.avenize.com/app`. This is not a pass.
- Acquisition readiness: 3 external blockers remain, including live Cloudflare verification and real production payment/revenue attribution. A source-only test payment is not revenue evidence.

### Ordered next actions

1. Regenerate and review production contract + Supabase manifests, preserving all security-sensitive classifications; commit only reviewed deterministic outputs.
2. Run exact-head CI, clean migration replay, database suites 21/22, Edge Functions typecheck, unit suite, CodeQL, Semgrep, ASAL-5 and acquisition readiness on the resulting SHA.
3. Fix only newly evidenced source failures; batch related changes before the next exact-head run.
4. Establish isolated Supabase Preview inputs and obtain a fresh Vercel Preview after the Hobby quota resets. Do not use production Supabase credentials in Preview.
5. Complete consent-denied / analytics-only / marketing-consent browser network proofs, including withdrawal and duplicate suppression.
6. Obtain controlled real payment → provider verification/webhook → ledger → entitlement → single Purchase event → attributed revenue evidence.
7. Arrange safe human/browser verification for Cloudflare-protected production headers and authenticated journeys; do not weaken Managed Challenge.
8. Independent exact-SHA review and release certification. Keep PR draft; no merge, production cutover, DNS/Worker change, production migration, payment action, customer-data change, credential rotation or paid Vercel upgrade.

**Evidence boundary:** the three source corrections above are not verified until the exact resulting head completes the relevant checks. Earlier READY Preview deployments do not validate this integrated head.
