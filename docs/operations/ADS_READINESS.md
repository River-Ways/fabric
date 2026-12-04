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

## Public-surface and secret-exposure gate

The pre-Ads public-surface gate runs the source scan as part of
`npm run security:all` and the production artifact scan as part of
`npm run build` after Vite output normalization. The Ads Readiness command also
runs the source scan and checks existing `dist/` artifacts when present.

The checks reject credential-like public paths, private-key/certificate
material, provider-secret-shaped tokens, public source-map files, inline maps and remote source-map URLs,
missing Vite source-map hardening, and missing secret/certificate ignore rules.
The gate is intentionally defensive: it does not claim that browser code can be
hidden or replace server-side authorization, RLS, secret scanning, or production
verification.

A `.map` file is always rejected. Inline source maps and remote source-map URLs are rejected. A relative `sourceMappingURL` is rejected when its target actually exists in the public build; dangling vendor references to absent map files are tolerated because they do not expose source-map content.

Commands:

- `npm run security:public-surface:source`
- `npm run security:public-surface:artifacts` (after a production build)
- `npm run security:public-surface` (combined check; requires `dist/`)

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
