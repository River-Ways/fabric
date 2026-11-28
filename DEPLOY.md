# Deploying Avenize

## Production deployment standard

Avenize production serving is Cloudflare-first. The application is built as a React/Vite SPA and deployed to Cloudflare Workers Static Assets. Vercel is not a production serving path.

The authoritative flow is:

1. Push/merge the approved code to `main`.
2. CI validates typecheck, tests, schema/contract checks, migrations, Edge Functions, design, performance and build gates.
3. The controlled GitHub Actions production workflow builds and deploys the exact approved SHA from `main` after explicit `PROMOTE` confirmation.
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
5. **Cloudflare production workflow** — the only approved production deployment path; Workers Builds automatic production deploys remain disabled by policy.

---

## Step 1: Cloudflare configuration

PR preview workers are separate disposable Workers (`avenize-pr-<number>`) and are not production deployments. The preview job uses the GitHub Environment named `preview` and requires dedicated `VITE_SUPABASE_PREVIEW_URL` and `VITE_SUPABASE_PREVIEW_ANON_KEY` secrets. It also compares the preview project URL with the repository's production Supabase URL and fails closed if they match or if the preview secrets are missing. Do not copy production credentials into the preview environment. The preview Worker is deleted when its PR closes.

The repository contains `wrangler.jsonc` with:

- Worker name `fabric`
- static assets served from `dist`
- SPA fallback routing
- zone-scoped Worker Routes for `avenize.com/*` and `app.avenize.com/*` (existing proxied DNS records are retained)
- `workers_dev` disabled for production

The controlled production workflow uses a tightly scoped Wrangler API token. Cloudflare Workers Builds is configured to build `main` and run `npx wrangler versions upload`, which creates a Worker version without promoting it to the active deployment. This preserves build evidence while keeping production activation on the controlled GitHub Actions promotion workflow. Cloudflare Worker Previews remain disabled in the connected account; PR previews therefore depend on the GitHub preview workflow, whose jobs are currently failing before any runner step executes. Do not put Cloudflare credentials in the repository or chat.

For CI/CD, Cloudflare documents the required `CLOUDFLARE_ACCOUNT_ID` and `CLOUDFLARE_API_TOKEN` secret pattern; scope the token to the smallest account/zone permissions needed.

---

## Step 2: Environment configuration

Browser-safe Supabase values belong in the Vite build environment (`VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`). Privileged secrets remain server-side/Edge-only.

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

For production releases, run `.github/workflows/cloudflare-production.yml` from `main` and enter `PROMOTE`. The workflow validates the approved source, builds, deploys to the `fabric` Worker, and runs the live verification gate. Do not enable automatic Workers Builds production deployment without an explicit release-policy change.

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

## Worker Routes

Cloudflare Worker Routes run the Avenize Worker in front of the existing proxied DNS records. The Worker handles:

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
