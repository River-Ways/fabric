# AVENIZE PRODUCTION READINESS

**Version:** 1.3 (2026-09-26). This document records current evidence, not aspirational readiness.

## Current verified state

```text
Repository main ........ PASS  (current main: f674e1f83d06a4caaaf786f07b30b2168487891c)
Database tables ....... PASS  (512 public base tables; 512/512 have RLS enabled)
Database views ........ PASS  (8 public views)
Database functions .... PASS  (619 public functions)
Migrations ............ PASS  (417 applied; latest 20260925231353)
Edge Functions ........ PASS  (active production function set verified)
Payments .............. PASS  (Paystack payment/reconciliation functions and active Edge Functions verified)
Localization .......... PASS  (40-language registry; 10 languages currently live only where complete catalogs exist)
CI execution .......... BLOCKED_EXTERNAL (GitHub runner allocation fails jobs before steps execute)
Production HTTP ....... BLOCKED_EXTERNAL (verification environment cannot reach avenize.com/app.avenize.com through the Cloudflare challenge boundary)
Cloudflare promotion .. UNVERIFIED (manual PROMOTE workflow cannot be dispatched from the connected GitHub tooling)
Authenticated E2E ...... UNVERIFIED (requires reachable authoritative production frontend)
Native device release . UNVERIFIED (requires signing secrets plus Android/iOS runner/device acceptance)
```

### Evidence notes

- The TypeScript regression in `src/pages/WorkflowBuilder.tsx` was fixed and merged; the canonical idempotency key is now a real template literal.
- Payment E2E/test classification, production-only funnel reporting, attribution separation, and customer-fee-aware Paystack reconciliation are merged and the corresponding live database migrations/functions are present.
- The localization architecture defines a 40-language global target. Only languages with complete catalogs are exposed in the live picker; planned languages remain gated until their catalogs are complete.
- The localization catalog gate is now enforced by both canonical CI and the manual Cloudflare production promotion workflow.
- Current Supabase counts are live-query evidence. They do not substitute for a successful frontend/browser production journey.

## CI / release gates

The canonical CI workflow includes typecheck, lint, schema drift, design/UI constitutions, UI contract, unit tests, database/migration tests, edge-function checks, UX gates, the localization catalog gate, and the build/E2E chain.

The Cloudflare production workflow is deliberately manual. It requires `PROMOTE`, enforces `main`, runs typecheck, unit tests, the localization catalog gate, the Cloudflare build/deploy, and then `scripts/verify-cloudflare-production.mjs` with live HTTP checks.

`scripts/verify-production.sh` remains a deeper Supabase/frontend contract sentinel used by other governance/test workflows. It is not a substitute for the authoritative Cloudflare promotion gate.

## Remaining release evidence

1. Restore a working GitHub Actions runner allocation so the full CI chain can execute.
2. Promote current `main` through the manual Cloudflare production workflow.
3. Verify the authoritative hosts:
   - `https://avenize.com/` → HTTP 200
   - `https://app.avenize.com/` → redirect to `/app`
   - `https://app.avenize.com/login` → HTTP 200
   - marketing signup → app-host redirect
   - R2 Tesseract asset → HTTP 200
4. Run authenticated signup → onboarding → first-workspace → core CRUD journey.
5. Run controlled Paystack checkout → provider verification/webhook → ledger → entitlement → email journey.
6. Verify analytics/consent/UTM attribution in production.
7. Execute Android/iOS signed release and real-device acceptance once signing credentials and runner/device access are available.

**Definition of done:** current `main` is promoted to the authoritative Cloudflare hosts, the live route gate passes, authenticated core journeys pass, payment settlement/entitlement is demonstrated, and native releases are accepted where native distribution is in scope.
