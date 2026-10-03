# Production evidence runbook

The production evidence workflow is intentionally manual and fail-closed.

## 1. Cloudflare

Run the **Avenize Production Evidence Gates** workflow with `run_cloudflare=true`.

A successful run must prove the live marketing/app routing contracts. A Cloudflare challenge remains an external blocker; source changes must not bypass it.

## 2. Authenticated production funnel

Run with `run_auth=true`.

Required repository secrets:
- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY` when using disposable E2E provisioning
- optionally `E2E_EMAIL` and `E2E_PASSWORD` for a dedicated E2E account

The funnel exercises production authentication, onboarding, membership/RLS, representative CRM/work/task/calendar writes, and canonical checkout initialization.

## 3. Real Paystack conversion proof

This is deliberately a two-phase process because a GitHub runner cannot click the Paystack authorization page for the operator.

### Phase A — initialize

Run the workflow with:
- `run_payment=true`
- `production_e2e_reference` empty

The job initializes the canonical checkout and prints:
- Paystack reference
- Paystack authorization URL

Use the dedicated E2E account to complete the real payment.

**Do not use a disposable account for Phase A.** The payment must remain associated with the account used in Phase B.

### Phase B — verify

Run the same workflow again with:
- `run_payment=true`
- `production_e2e_reference=<reference from Phase A>`

The verifier then proves:
1. Paystack verification reaches success.
2. The Avenize payment ledger contains the provider reference.
3. Currency, plan and billing cycle match.
4. Subscription becomes active.
5. Entitlement is active.

The proof does not claim success merely because checkout initialized.

## 4. Native release

Run **Avenize Mobile Signed Release** only after the signing secrets are configured.

Certification requires actual APK/AAB and IPA artifacts plus real-device acceptance. A successful workflow definition alone is not evidence.

## 5. Final acquisition gate

Only after the external evidence above exists should `npm run avenize:ads-readiness` be treated as the final source-side gate. The gate remains fail-closed and does not convert missing external evidence into a green launch decision.
