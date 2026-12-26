# Deploying Avenize

## Production deployment standard

Vercel is the intended primary web deployment platform for Avenize. The application is a React/Vite SPA built to `dist`. The existing Vercel project is `fabric`, connected to `River-Ways/fabric`, with `main` as the intended production branch.

Cloudflare remains a controlled fallback during the migration. Do not cut over DNS, remove the Worker, or promote the fallback as part of routine Vercel setup.

The standard remains **CODE ≠ BUILD ≠ PREVIEW ≠ LIVE ≠ REAL JOURNEY** until these layers agree.

## Architecture

- `avenize.com` — public marketing website
- `app.avenize.com` — authenticated Avenize application
- Vercel — primary web build, hosting, routing and CDN
- Cloudflare — retained fallback and existing R2 OCR asset origin
- Supabase — database, authentication, Edge Functions, Storage and Realtime

## Repository build contract

- Framework: Vite
- Install command: `npm ci`
- Build command: `npm run build`
- Output directory: `dist`
- Configuration: `vercel.json`
- Static deployment contract: `npm run verify:vercel-config`

The Vercel config defines canonical host redirects, app SPA fallback, public marketing SPA routes, browser security headers, consent-gated Meta Pixel CSP allowance, immutable hashed-asset caching, service-worker scope/revalidation and noindex/no-store rules for app/authentication routes.

The config does not by itself prove the Vercel dashboard settings or the served result. Preview acceptance is mandatory.

## Environment configuration

The Vite build inlines browser configuration. Vercel Production and Preview environments must contain:

- `VITE_SUPABASE_URL`
- `VITE_SUPABASE_ANON_KEY`
- `VITE_META_PIXEL_ID` (required to enable Meta Pixel measurement; optional only if Ads Gate is intentionally running without Meta measurement)

The Supabase anon/publishable key is designed for browser use and is not a service-role key. Privileged secrets (service-role, payment provider, email provider and other backend credentials) must remain in Supabase Edge Function secrets or protected server-only environments. Never print or commit environment values.

The production build runs `verify:deploy-env` before Vite. Vercel sets `VERCEL=1`, which makes missing or malformed Supabase browser configuration a hard failure. The build then runs a Vercel-only post-build check that rejects placeholder endpoints and missing publishable keys. Never print the values.

## Vercel project settings (operator verification)

Before a customer-facing release, verify in the Vercel dashboard:

1. Team/project is the intended `fabric` project.
2. Git repository is `River-Ways/fabric`.
3. Production branch is `main`.
4. Build/install/output settings agree with this document and `vercel.json`.
5. Production and Preview environment variable names and scopes are correct; inspect presence only, never expose values.
6. Public production deployment is not blocked by Vercel Authentication/SSO. Preview protection may remain enabled if the test runner has a safe authorized access path.
7. `avenize.com` and `app.avenize.com` are assigned to this project, verified and TLS-ready.
8. The deployment being tested is built from the exact reviewed Git SHA.

Do not disable protection or change domain assignments simply to make a test pass.

## Supabase and backend

Supabase remains the backend. Vercel does not replace Supabase Edge Functions, database migrations, or scheduled backend jobs. Confirm the Supabase Auth Site URL and redirect allowlist cover the canonical production domains and any authorized Preview callback origins.

The existing Tesseract OCR runtime uses the Cloudflare-hosted asset origin. Keep that origin available until a separate asset migration is tested and certified. Verify CORS and worker/WASM/language asset delivery from the Vercel Preview.

## Preview and release acceptance

1. The PR passes required GitHub CI, including typecheck, lint, unit tests, database/RLS checks, Edge Function checks, localization, design, UX and build.
2. `npm run verify:vercel-config` passes.
3. Vercel creates a Preview from the exact PR SHA.
4. Verify served bundle configuration against the real Supabase project without printing the URL/key.
5. Verify apex and app hosts, canonical redirects, static marketing pages, public SPA routes, unknown-path 404s, SPA deep links and query-string preservation.
6. Verify security headers, CSP, Meta Pixel script loading, immutable assets, service-worker scope, OCR assets and CORS.
7. Run browser tests for consent denied, analytics-only, marketing granted and withdrawal. Denied/withdrawn states must emit no Meta requests.
8. Run authentication, signup, email confirmation and recovery against approved test accounts.
9. Run payment/refund/entitlement journeys only with provider sandbox/test data and persisted test records.
10. Independently rerun acceptance against the same exact SHA.

For an explicitly authorized manual production deployment, `npm run deploy` invokes the Vercel CLI. The normal path remains the connected Git integration on `main`; the Cloudflare fallback is available only through `npm run deploy:cloudflare` and its separate manual promotion controls.

Only after the exact candidate is certified may the owner authorize production release or DNS/domain cutover. This repository change does not perform either action.

## Cloudflare fallback

The Cloudflare Worker and manual promotion workflow are retained as a standby path. See [Cloudflare production fallback](docs/operations/CLOUDFLARE_PRODUCTION.md). They must not be mistaken for proof that the Vercel candidate is ready. Do not run the Cloudflare production promotion workflow during the Vercel migration unless the owner explicitly chooses the fallback.

## Troubleshooting

### Vercel build is skipped

Check the project Git integration settings and the current branch's `vercel.json`. The old `scripts/vercel-ignore-command.mjs` skip hook has been removed. Confirm the project is connected to the intended repository and branch.

### Authentication fails on Preview

Check the exact Preview origin in the Supabase Auth redirect allowlist, the canonical callback helper and the Preview build's Supabase configuration. Do not widen production redirects indiscriminately.

### Meta Pixel does not load

Confirm `VITE_META_PIXEL_ID` is present in the build environment, the user has granted marketing consent, and the served CSP permits `https://connect.facebook.net`. Never relax consent gating to make a test pass.

### Production verification fails

Record the exact deployment URL and Git SHA, inspect response headers and browser traces, classify the failure, fix the source/configuration and rerun the same acceptance suite. A READY deployment is not certification.

## Release discipline

- Never promote an older deployment because it is available.
- A deployment is not released until the exact SHA passed the current gates and the owner authorizes release.
- No production DNS/domain cutover, database migration, payment write, or production configuration change is implied by repository compliance work.
