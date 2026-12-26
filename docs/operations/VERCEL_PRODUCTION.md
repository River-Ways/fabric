# Avenize Vercel Production Target

## Platform decision

As of 2026-12-26, Vercel is Avenize's intended primary production platform. The canonical project is `fabric`, connected to `River-Ways/fabric`. It carries the `avenize.com` and `app.avenize.com` custom domains.

The separate `fabric-live` project has no configured environment variables and no Avenize custom domains. It is not the migration target.

Cloudflare Worker `avenize` remains the current live serving path until the Vercel candidate is certified and the owner explicitly approves the production cutover. Keep it intact as rollback/fallback. This document does not authorize DNS changes, production deployment, Worker shutdown or domain reassignment.

## Current Vercel state

- Project: `fabric` (Vite), team plan Hobby.
- Repository: `River-Ways/fabric`.
- Intended production branch: `main`.
- Project domains: `avenize.com`, `app.avenize.com`.
- Required public build-variable names are present in Production and Preview: `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `VITE_META_PIXEL_ID`. Values were not retrieved. Production and Preview target values must be verified without exposing secrets; Preview must use the approved isolated staging Supabase project.
- Preview deployments remain protected by Vercel SSO. Keep protection enabled and use an approved authenticated QA path.
- Repository policy currently keeps `main`, `release/*`, `hotfix/*` and all other branches disabled. Only `feat/avenize-growth-referral-implementation-20261225` is allowlisted for Preview. This is not production enablement.

## Preview evidence

A Vercel Preview completed at commit `b4fe9b09e3a754efcf8c16f0bd7b563ae8a5a5a2`:

- `npm ci` installed 351 packages.
- npm reported zero vulnerabilities.
- Deployment environment preflight passed for the public Supabase and Meta variable names.
- ASAL-5 secret scan and static security gate passed.
- Vite build completed.
- Artifact checks confirmed the configured Supabase project was embedded and the placeholder endpoint was absent.
- Deployment completed successfully.

This Preview predates the later Vercel measurement rewrite, deployment verifier and deployment-contract test changes. It does not certify the current branch head. The exact-head Preview is still required. The Vercel Free build-rate limit has blocked the latest exact-head check; do not upgrade the plan. Retry after the limit resets.

## Build contract

- Framework: Vite.
- Install: `npm ci`.
- Build: `npm run build`.
- Output: `dist`.
- Configuration: `vercel.json`.
- Static deployment contract: `npm run verify:vercel-config`.

The Vercel configuration must preserve canonical host routing, app SPA fallback, public marketing routes, security headers, consent-gated Meta Pixel CSP, immutable asset caching, service-worker scope/revalidation and noindex/no-store rules for authenticated routes.

## First-party measurement

The Vercel target routes `/metrics/*` to `/api/metrics` through a fixed-path rewrite. The API handler uses `api/lib/measurementPrivacy.js` to pin the upstream to `https://fps.goog`, sanitize direct identifiers and page locations, limit accepted methods and payload size, and forward only approved headers.

The Cloudflare fallback retains its Worker metrics gateway. Keep both implementations aligned and covered by tests until the Vercel production cutover is complete. Do not enable any separate GA4 Measurement Protocol gateway that requires an unprovisioned secret.

## Release acceptance

Before enabling Vercel Production or changing traffic, all of the following must be true on one exact reviewed SHA:

1. Required GitHub CI is green, including typecheck, lint, unit, database/migration, RLS, security, dependency and feature-completeness gates.
2. `npm run verify:vercel-config` and the deployment-contract tests pass.
3. A Vercel Preview is READY for that exact SHA.
4. The built browser configuration is verified against the approved Supabase project without printing public or privileged values.
5. Apex/app routing, redirects, SPA deep links, public static pages, unknown-path 404s and query preservation are browser-tested.
6. Security headers, CSP, consent behavior, Meta Pixel suppression/withdrawal, metrics sanitization, assets, service-worker behavior and OCR CORS are verified.
7. Signup, email confirmation, recovery and onboarding work against approved test accounts.
8. Payment, refund, subscription and entitlement journeys pass with provider sandbox/test data and persisted evidence.
9. Database migration rehearsal, production project identity and authorization/tenant-isolation evidence are certified.
10. Independent validation is complete and the owner explicitly approves the production release.

Until then, `main` remains disabled for Vercel Production. Do not disable Preview SSO, alter domains, change DNS, apply production migrations, initiate real payments or purchase a Vercel upgrade as part of routine readiness work.

## Rollback and fallback

Keep the existing Cloudflare Worker, DNS proxying, R2 OCR assets and current routing available until Vercel is serving the approved production release and post-release health/customer journeys are verified. Cloudflare fallback promotion is a separate owner decision, not the normal release path.

## Release discipline

- CODE ≠ BUILD ≠ PREVIEW ≠ LIVE ≠ REAL JOURNEY.
- A READY Preview is not production certification.
- A prior successful SHA does not certify later changes.
- Never promote an older deployment merely because it is available.
- Record exact SHA, deployment ID, verification evidence and rollback target for every release decision.
