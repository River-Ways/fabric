# Avenize Client Payment Gate — the deterministic launch definition

The sole definition of "launchable". **Nothing else gates mass marketing.**

Green only when **every** line below is true, verified against **production** (never inferred from local/Postgres results).

## Gate checklist (P0)

| # | Check | Production evidence required | Status |
|---|-------|------------------------------|--------|
| 1 | Frontend accessible | `curl -fs ${APP_URL}/` → 200, current SPA shell | |
| 2 | Auth healthy | `/auth/v1/health` → 200 | |
| 3 | Critical RPC contracts correct | `create_business_and_owner`, `business_brain`, `current_metrics`, `open_recommendations`, `my_payment_request` — wire-verify with real signatures | |
| 4 | Checkout deployed | `subscription-management` OPTIONS → non-404; server-side price | |
| 5 | Paystack webhook deployed | `paystack-webhook` OPTIONS → 204/200; HMAC-gated | |
| 6 | Paystack verify deployed | `paystack-verify` JWT-gated | |
| 7 | Live DB reconciliation | `Database/RPC` gate PASS; missing objects = 0; drift = 0 | |
| 8 | Email service deployed | `email-service` OPTIONS → non-404 | |
| 9 | Resend webhook deployed + configured | `resend-webhook` OPTIONS → non-404; `RESEND_WEBHOOK_SECRET` set | |
| 10 | Production secrets configured | `PAYSTACK_SECRET_KEY`, `RESEND_API_KEY`, `EMAIL_FROM`, `RESEND_WEBHOOK_SECRET`, `APP_URL` (+ optional cron secrets) | |
| 11 | Confirmed test account available | `E2E_EMAIL` / `E2E_PASSWORD` log in successfully for auth-flow testing only; it is not payment or revenue evidence | |
| 12 | Fresh-user journey passes | signup → confirmation → login → create_business_and_owner → membership → intelligence | |
| 13 | Returning-user journey passes | re-login → no re-onboarding → `resolve_current_user_context` agrees | |
| 14 | First real customer live payment passes end-to-end | A real customer explicitly completes a live-mode payment; provider transaction → signed webhook → server verification → ledger → subscription/entitlement. Test-mode and reserved E2E identities do not count. | |
| 15 | Subscription/entitlement confirmed | paid customer has correct `plan_code`/`status`; product access works | |
| 16 | Email delivery confirmed | real queue_email → provider_message_id persisted → webhook status advances | |
| 17 | No-payment never grants | fresh/abandoned/failed payment exposes no paid entitlement | |
| 18 | Production gates GREEN | `verify-production.sh` → `PRODUCTION READY`; `e2e-production.sh` → `CLIENT PAYMENT GATE PASS` | |
| 19 | Revenue attribution reconciled | The same verified live transaction is attributable to the correct business, plan, currency, net/gross amount, fees, ledger entry, and reporting totals | |

**Final verdict:** `CLIENT PAYMENT GATE = GREEN` only when all 19 above hold, with the exact evidence appended (report artifact: `supabase/contract/verification_report.json` + `e2e-production.sh` output). Until then, the honest verdict is `NOT READY` — and every missing row names the exact object + its canonical migration.

## The P0 execution sequence (frozen)

**Production safety:** The commands below can mutate production. Do not apply migrations, deploy Edge Functions, or set/rotate production secrets until the user explicitly approves that specific operation. Until then, perform read-only verification only. Never use test-mode or reserved E2E identities as proof of real customer revenue.

```bash
: "${SUPABASE_DB_URL:?Set this in the approved secret manager; never commit a database connection string}"
export SUPABASE_ACCESS_TOKEN='sbp_****'
export PAYSTACK_SECRET_KEY='sk_live_****'
export RESEND_API_KEY='re_****'
export EMAIL_FROM='Avenize <hello@avenize.app>'
export RESEND_WEBHOOK_SECRET='whsec_****'
export APP_URL='https://app.avenize.com'
export E2E_EMAIL='...'                 # auth-flow tests only; never payment proof
export E2E_PASSWORD='...'

# Real-customer payment proof: configure locally/through the approved secret manager.
# Never commit or paste customer credentials into chat. Do not set the approval flag
# until the customer has explicitly agreed to complete a live charge.
export PRODUCTION_PAYMENT_CUSTOMER_EMAIL='...'
export PRODUCTION_PAYMENT_CUSTOMER_PASSWORD='...'
export PRODUCTION_PAYMENT_CUSTOMER_IS_REAL='1'
export PRODUCTION_PAYMENT_CURRENCY='NGN'       # or USD
export PRODUCTION_PAYMENT_PLAN='starter'
export PRODUCTION_PAYMENT_BILLING='monthly'    # or yearly
export PRODUCTION_PAYMENT_ATTRIBUTION_SOURCE='...'  # actual acquisition source
export PRODUCTION_PAYMENT_ATTRIBUTION_MEDIUM='...'  # actual acquisition medium
# Only when starting a NEW live checkout after explicit customer approval:
export PRODUCTION_LIVE_PAYMENT_APPROVAL='I_APPROVE_LIVE_PAYMENT'
# To verify an already completed reference without starting another charge:
# export PRODUCTION_PAYMENT_REFERENCE='...'

bash scripts/apply_migrations_live.sh        # → Database/RPC gate
bash scripts/deploy_edge_functions.sh       # → Email + all edge fns
supabase secrets set ... --project-ref kgsgqvatyleetyquffya
bash scripts/verify-production.sh          # → PRODUCTION READY
bash scripts/e2e-production.sh            # → CLIENT PAYMENT GATE PASS
# Only after explicit approval and real-customer credentials are configured:
node scripts/payment-production-proof.mjs
```

## Enhancements start only after gate green

P1 → P4 (product analytics, observability, conversational intelligence, UX/PWA/mobile, integrations) — each behind a `REQUIRED ENHANCEMENT REPORT` (ADOPT/ADAPT/STUDY/REJECT) per the master directive §32. No new recurring-cost dependency without explicit approval.