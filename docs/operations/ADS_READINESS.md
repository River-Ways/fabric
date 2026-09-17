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
