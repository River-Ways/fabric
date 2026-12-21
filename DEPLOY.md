# Deploying Avenize

## Production deployment standard

Avenize production serving is Cloudflare-first. The application is built as a React/Vite SPA and deployed to Cloudflare Workers Static Assets. Vercel is not a production serving path.

The authoritative flow is:

1. Push/merge the approved code to `main`.
2. CircleCI is the target for source validation. The initial `.circleci/config.yml` runs locked install, typecheck, lint, unit tests, UI contracts, localization, harness, anti-slop, store-readiness, Cloudflare config/build checks and the production build. The migration is incomplete until the remaining database, security, preview and certification workflows have equivalent successful CircleCI evidence.
3. Until CircleCI release parity is independently verified and approved, the controlled GitHub Actions Wrangler workflow remains the active manual production-promotion path and builds/deploys only the exact approved SHA.
4. Cloudflare serves `avenize.com` and `app.avenize.com` through the Avenize Worker with SPA routing and host-aware redirects.
5. Live verification validates the deployed contract and real production journeys.

The standard remains **CODE ≠ LOCAL ≠ LIVE ≠ REAL JOURNEY** until these layers agree.

---

## Architecture

- `avenize.com` — public marketing website
- `app.avenize.com` — authenticated Avenize application
- Cloudflare Workers — production web origin and edge delivery
- `assets.avenize.com` — Cloudflare R2 assets, including self-hosted OCR resources
- Supabase — database, authentication, Edge Functions, Storage and Realtime
- Vercel — disabled for production deployments

Cloudflare's current Workers Static Assets model supports React/Vite SPAs and `single-page-application` routing directly from the Worker configuration.

---

## Prerequisites

1. **GitHub Repository** — approved source is pushed to GitHub.
2. **Supabase Project** — production backend is provisioned and contract-verified.
3. **Cloudflare zone** — `avenize.com` is active in Cloudflare.
4. **Cloudflare Worker** — the `wrangler.jsonc` configuration is connected to the production Worker.
5. **CircleCI** — target CI validation platform; the initial pipeline is non-deploying.
6. **GitHub Actions** — current manual production-promotion mechanism only, retained until CircleCI release parity is verified and separately approved.

---

## Step 1: Cloudflare configuration

The repository contains `wrangler.jsonc` with:

- Worker name `fabric` (the currently routed production Worker)
- static assets served from `dist`
- SPA fallback routing
- custom domains for `avenize.com` and `app.avenize.com`
- `workers_dev` disabled for production

Production is promoted only through the controlled GitHub Actions workflow and a tightly scoped Wrangler API token while CircleCI release parity remains unverified. The CircleCI pipeline must not deploy, change routes, or mutate production configuration. Do not put Cloudflare credentials in the repository or chat.

For CI/CD, Cloudflare documents the required `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_API_TOKEN` secret pattern; scope the token to the smallest account/zone permissions needed.

---

## Step 2: Environment configuration

Browser-safe Supabase values belong in the Vite build environment (`VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`). Privileged secrets remain server-side/Edge-only.

Public Avenize lead forms also require `VITE_PLATFORM_LEAD_SLUG`, set to the existing platform-owned `businesses.slug`. Business-owned forms use `/lead/b/<slug>`. This is a public routing identifier, not a secret; production and preview builds fail closed if it is absent or malformed.

Cloudflare build settings must provide the same build-time variables that the approved application expects. Do not copy production secrets into source control.

---

## Step 3: Database and backend

Database migrations are authoritative in `supabase/migrations/` and are validated by CI and the production contract gate. Do not manually replay an old migration subset against production.

For a live repair, create a new forward migration, apply it to the production Supabase project, verify the resulting object/data state, then commit the same migration to `main`.

---

## Step 4: Deployment

Preferred production flow:

```bash
npm run deploy:cloudflare
```

Production promotion is deliberately manual through `.github/workflows/cloudflare-production.yml`; it requires `main`, an explicit `PROMOTE` confirmation and the protected `production` environment. Do not enable a second automatic Cloudflare Workers Builds production trigger.

Do not use `npm run deploy` with Vercel. The repository's `deploy` script now delegates to Cloudflare.

---

## Step 5: Production verification

A deployment is not considered complete until all of the following are evidenced:

- [ ] Exact approved Git SHA is running in Cloudflare
- [ ] Production contract verification passes
- [ ] Real production E2E journey passes
- [ ] Unified live certification passes
- [ ] Authentication/onboarding works
- [ ] Tenant isolation is verified
- [ ] Core business workflows work
- [ ] Reporting/intelligence works against live business data
- [ ] Payments and subscription entitlements work
- [ ] Email/notifications work
- [ ] Branding and responsive UI are verified
- [ ] Cloudflare Worker/domain health is verified
- [ ] R2 asset delivery and OCR worker resources are verified
- [ ] Flamegraph/performance artifact has been reviewed for the release

---

## Custom domains

Cloudflare Custom Domains are the production origin for the Avenize Worker. The Worker handles:

- `avenize.com` public marketing traffic
- `app.avenize.com` application traffic
- root-to-`/app` application redirect
- application-route redirects from the marketing hostname
- legacy `www.avenize.com` and `avenize.riverwayse.com` redirects

Do not recreate these routes in Vercel.

---

## Troubleshooting

### Cloudflare deployment fails
- Inspect the Workers Builds result or Wrangler output first.
- Verify the Cloudflare account/zone and Worker configuration.
- Verify the build environment has the required Vite variables.
- Reproduce `npm run typecheck`, `npm run lint`, `npm run test:unit`, and `npm run build` locally where appropriate.

### Production contract fails
- Inspect the contract verifier output.
- Compare live Supabase objects against the committed migration/contract state.
- Repair with a new forward migration; do not edit history to hide drift.

### Runtime errors
- Check Cloudflare Worker logs/observability for the active deployment.
- Check Supabase Edge Function and database health.
- Fix the underlying cause, then redeploy and rerun the full production gate.

### Release discipline
- Never promote an older deployment simply because it is available.
- Production must point to the exact SHA that passed the current release gates.
- Vercel production deployments remain disabled.
