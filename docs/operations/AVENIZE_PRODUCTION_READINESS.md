# AVENIZE PRODUCTION READINESS

**Current status — 2026-10-25 (supersedes the 2026-10-13 assessment; the live
production database and public HTTP positions were re-measured today).**

```text
Authoritative host ........ Cloudflare Workers
Current main / source PRs . Open implementation PRs; new fixes not yet merged
Live Supabase migrations .. Latest applied version 20261009215750 (read-only inventory)
Signature public RPCs ..... BLOCKED: live anon EXECUTE grants absent for lookup + record; fix in draft PR #458
Signature expiry guards ... BLOCKED: live definitions are older; fix in draft PR #458
Currency missing-rate ..... BLOCKED: live RPC still defaults missing rates to 1; fix in draft PR #461
SSO provider lookup ....... BLOCKED: live valid-slug path has aggregate SELECT without RETURN; fix in draft PR #471
Pricing → login return .... SOURCE FIX PROPOSED in draft PR #469; test execution not run
Attendance clock-out ...... SOURCE FIX PROPOSED in draft PR #470; test execution not run
Unknown pricing plan ...... SOURCE FIX PROPOSED in draft PR #472; test execution not run
GitHub Actions ............ BLOCKED_EXTERNAL (sampled jobs had no executed steps/logs; see CL-64)
Discovery/infra CI gates ... SOURCE FIX PROPOSED in draft PR #474; old gates required Vercel rewrites/headers
Local gates ............... PASS (2026-10-25: tsc 0, vitest 1668/1668, build 0, governance RELEASE APPROVED 100% P0-P4=0)
Cloudflare promotion ...... BLOCKED / owner-authorized manual workflow required
Public production HTTP .... PASS (2026-10-25: avenize.com + app.avenize.com reachable; the Cloudflare challenge that returned 403 is gone)
Authenticated browser E2E . NOT RUN
Payment lifecycle proof ... BLOCKED; deliberately last (settle_verified_paystack_payment absent live)
Ads readiness ............. NO-GO (2026-10-25 — see ADVERTISING_GATE_STATUS.md)
```

Read-only production inspection was performed; no production migrations, secrets, or customer data were changed. The detailed closeout ledger is [here](../intelligence/PRE_ADS_CLOSEOUT_EXECUTION.md), and the live issue is [#462](https://github.com/akinsify00511-cpu/fabric/issues/462).

## Historical snapshot — 2026-09-28

**Version:** 1.7 (2026-10-13). This document records current evidence, not aspirational readiness.

## Current verified state

```text
Repository main ........ PASS  (current main verified at `678bc4e67a92b2c2396e757e3738b99b2b4a68bf` during this evidence refresh)
Database tables ....... PASS  (517 public base tables; 517/517 have RLS enabled)
Database views ........ PASS  (8 public views)
Database functions .... PASS  (current live function inventory verified)
Migrations ............ PASS  (current live migration history is ahead of the earlier evidence snapshot; latest repository closure evidence records `20260928223000`)
Edge Functions ........ PASS  (active production function set verified)
Payments .............. PASS  (Paystack payment/reconciliation functions and active Edge Functions verified)
Localization .......... PASS  (40-language registry; 10 languages currently live only where complete catalogs exist; shared locale-formatting pass merged)
Visual system ......... PASS  (Hanken product font, visual tokens/card/icon foundation, finance migration and browser regression gate merged)
CI execution .......... BLOCKED_EXTERNAL (GitHub runner allocation fails jobs before steps execute)
Production HTTP ....... PASS  (measured 2026-10-25: the Cloudflare managed challenge is gone; avenize.com 200, app.avenize.com 307, robots.txt/sitemap.xml 200, real CSP + HSTS present)
Cloudflare promotion .. PATH UNCONFIRMED (the manual PROMOTE workflow has NEVER succeeded: 38 failures / 0 successes, all pre-allocation runner failures. Production is live and its bundle is content-identical to `main`, so deployment appears to flow through a dashboard-configured Cloudflare Workers git integration rather than this workflow. Confirm in the Cloudflare dashboard; see DEPLOYED_COMMIT_AND_CI_PATH_2026-10-25.md)
Authenticated E2E ...... BLOCKED (requires live settlement function applied + a test account; see CL-12)
Native device release . UNVERIFIED (requires signing secrets plus Android/iOS runner/device acceptance)
```

### Evidence notes

- The TypeScript regression in `src/pages/WorkflowBuilder.tsx` was fixed and merged; the canonical idempotency key is now a real template literal.
- Payment E2E/test classification, production-only funnel reporting, attribution separation, and customer-fee-aware Paystack reconciliation are merged and the corresponding live database migrations/functions are present.
- The localization architecture defines a 40-language global target. Only languages with complete catalogs are exposed in the live picker; planned languages remain gated until their catalogs are complete.
- The shared locale-formatting migration is merged, the global app shell localization is merged, and the remaining UI formatter-gate closeout is merged in PR #237. Business currency is independent from selected language, relative time uses the active locale, and audited customer-facing regional formatting is routed through the shared runtime.
- The Avenize visual-system foundation, Hanken product font, finance visual-card migration, and automated visual-system browser regression gate are merged.
- The legacy `subscription-checkout` Edge Function remains deployed only as an explicit HTTP 410 tombstone; `subscription-management` is the canonical checkout path.
- Current Supabase migration and runtime evidence is live-query evidence; the repository closure record has since advanced beyond the earlier evidence snapshot. The webhook delivery worker was also exercised with a controlled probe: queued delivery → worker claim → HTTP 200 → success state → delivery log, then the probe rows were removed. They do not substitute for a successful frontend/browser production journey.
- Supabase advisors currently report warning classes that require intentional review rather than blanket suppression: 17 anonymous SECURITY DEFINER functions, 334 authenticated SECURITY DEFINER functions, one RLS-enabled/no-policy table, leaked-password protection disabled, 206 auth-RLS initplan findings, and 1,133 multiple-permissive-policy findings. These are not being reclassified as launch blockers without reviewing each function/policy's intended boundary.

## CI / release gates

The canonical CI workflow includes typecheck, lint, schema drift, design/UI constitutions, UI contract, unit tests, database/migration tests, edge-function checks, UX gates, the localization catalog gate, and the build/E2E chain.

The Cloudflare production workflow is deliberately manual. It requires `PROMOTE`, enforces `main`, runs typecheck, unit tests, the localization catalog gate, the Cloudflare build/deploy, and then `scripts/verify-cloudflare-production.mjs` with live HTTP checks.

`scripts/verify-production.sh` remains a deeper Supabase/frontend contract sentinel used by other governance/test workflows. It is not a substitute for the authoritative Cloudflare promotion gate.

## Remaining release evidence

1. Restore a working GitHub Actions runner allocation so the full CI chain can execute.
2. Confirm the real Cloudflare deployment path in the dashboard. Do NOT rely on the
   manual PROMOTE workflow: it has never succeeded (38 failures / 0 successes, all
   runner-allocation failures), yet production is live and current with `main`.
3. Verify the authoritative hosts (measured 2026-10-25; challenge boundary removed):
   - `https://avenize.com/` → HTTP 200
   - `https://app.avenize.com/` → HTTP 307
   - `https://avenize.com/robots.txt` and `/sitemap.xml` → HTTP 200
   - real `content-security-policy` + `strict-transport-security` present
4. Run authenticated signup → onboarding → first-workspace → core CRUD journey.
5. Run controlled Paystack checkout → provider verification/webhook → ledger → entitlement → email journey.
6. Verify analytics/consent/UTM attribution in production.
7. Execute Android/iOS signed release and real-device acceptance once signing credentials and runner/device access are available.
8. No stale localization closeout branch remains on the release path: PR #237 was reconciled from current `main` and merged. Remaining production evidence is runtime/CI verification rather than another localization branch merge.

**Definition of done:** current `main` is promoted to the authoritative Cloudflare hosts, the live route gate passes, authenticated core journeys pass, payment settlement/entitlement is demonstrated, and native releases are accepted where native distribution is in scope.
