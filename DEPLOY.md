# Deploying Avenize

## Production deployment standard

**Vercel is the intended production hosting and deployment platform. Cloudflare is the existing production-serving path and must remain intact until a Vercel candidate is independently verified and the production cutover is explicitly approved.** A Preview deployment is not a production release.

The safe transition flow is:

1. Push the approved code to the working branch and run exact-head CI.
2. Let Vercel build an isolated Preview from the exact candidate SHA.
3. Verify the Preview artifact, environment configuration, routes, authentication journeys, consent-gated advertising behavior, performance and security.
4. Reconcile Cloudflare-only routing, Worker and asset behavior with the Vercel candidate.
5. Record independent verification evidence and obtain explicit approval for production cutover.
6. Only after approval, execute a controlled production promotion and DNS/traffic transition with rollback evidence.
7. Verify the live production contract and real customer journeys against the promoted SHA.

**Until step 5 is complete, do not promote Vercel to production, change DNS, disable the Cloudflare Worker, or otherwise switch production traffic.**

The standard remains **CODE ≠ LOCAL ≠ PREVIEW ≠ LIVE ≠ REAL JOURNEY** until these layers agree.

---

## Architecture

- `avenize.com` — public marketing website
- `app.avenize.com` — authenticated Avenize application
- Vercel — intended production hosting/deployment platform; Preview validation is the current safe candidate path
- Cloudflare Workers — existing production web origin and edge delivery; preserve until an approved Vercel cutover
- `assets.avenize.com` — existing Cloudflare R2 assets, including self-hosted OCR resources; reconcile before cutover
- Supabase — database, authentication, Edge Functions, Storage and Realtime

Cloudflare's current Workers Static Assets model supports React/Vite SPAs and `single-page-application` routing directly from the Worker configuration.

---

## Prerequisites

1. **GitHub Repository** — approved source is pushed to GitHub and exact-head CI is enabled.
2. **Supabase Project** — production backend is provisioned and contract-verified.
3. **Vercel Project** — the Avenize project is linked to the repository and Preview environment configuration is verified.
4. **Existing Cloudflare zone/Worker** — preserve current production serving and rollback capability until the approved Vercel cutover.
5. **Vercel Preview** — an isolated Preview deployment is available for candidate validation; Preview must not be promoted automatically to production.

---

## Step 1: Existing Cloudflare serving configuration (preserve)

The repository contains `wrangler.jsonc` for the existing Worker:

- Worker name `avenize`
- static assets served from `dist`
- SPA fallback routing
- custom domains for `avenize.com` and `app.avenize.com`
- `workers_dev` disabled for production

Keep this configuration and its current production behavior available during the Vercel candidate validation. Do not change Worker routes, disable the Worker, alter DNS, or deploy a new production Worker as part of routine Vercel Preview work. Any emergency maintenance of the existing serving path must be treated separately from the planned Vercel cutover.

Where Cloudflare credentials are required for read-only verification or explicitly approved maintenance, keep them in the provider's secret store and scope access to the smallest account/zone permissions needed. Never put Cloudflare credentials in the repository or chat.

---

## Step 2: Environment configuration

Browser-safe Supabase values belong in the Vite build environment (`VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`). The Vercel Preview must receive the correct browser-safe values and `VITE_META_PIXEL_ID`; privileged secrets remain server-side/Edge-only and must never be exposed in the browser bundle.

The existing Cloudflare environment must remain stable while it serves production. Reconcile required build-time values with Vercel Preview without copying production secrets into source control or disclosing secret values.

---

## Step 3: Database and backend

Database migrations are authoritative in `supabase/migrations/` and are validated by CI and the production contract gate. Do not manually replay an old migration subset against production.

For a live repair, create a new forward migration, apply it to the production Supabase project, verify the resulting object/data state, then commit the same migration to `main`.

---

## Step 4: Candidate deployment and production release

Use the Vercel Git integration or the default `npm run deploy` command to create an isolated Preview from the exact branch SHA. The Vercel build command runs `REQUIRE_DEPLOY_ENV=1 npm run verify:deploy-env`, `npm run build` and `npm run verify:vercel-build` in order. After a Preview is created, run `VERCEL_PREVIEW_URL=https://[exact-preview].vercel.app npm run verify:vercel-preview`; if Deployment Protection is enabled, supply `VERCEL_AUTOMATION_BYPASS_SECRET` through the environment without printing it. Never copy production credentials into CI or a Preview environment; use the dedicated isolated Preview Supabase project and verify its project ref differs from Production.

The generic `npm run deploy` and `npm run deploy:preview` commands now target **Vercel Preview**. They run `vercel build --target=preview` (which applies the required Supabase/Ads artifact preflight) followed by `vercel deploy --prebuilt`. The explicit `deploy:cloudflare` and `deploy:cloudflare:preview` commands remain only for controlled maintenance/rollback of the existing Worker; they are not the default deployment path.

Vercel Production is a separate, manual operation through `npm run deploy:vercel:production`. That command refuses to run unless `AVENIZE_PRODUCTION_RELEASE_APPROVED=1`, `AVENIZE_VERCEL_PREVIEW_EVIDENCE=PASS`, `AVENIZE_RELEASE_CERTIFICATION=PASS`, `AVENIZE_SECURITY_HEADERS_EVIDENCE=PASS`, `AVENIZE_APPROVED_RELEASE_SHA` matching the exact approved 40-character Git SHA, a clean checkout on `main`, and the invocation is outside CI. Vercel's automatic Git deployment from `main` remains disabled. Do not set these approval variables or promote a Vercel deployment as part of routine Preview validation.

Production promotion and DNS/traffic cutover require the candidate verification record and explicit approval. Keep the existing Cloudflare Worker and routing available for rollback until the approved transition is complete.

**Security-header ownership is a cutover gate.** The current Worker supplies CSP, HSTS, framing, referrer, permissions and cache headers. The Vercel candidate must prove equivalent headers at its Preview origin, either through Vercel configuration or a verified Cloudflare edge policy that remains in the request path. Do not remove the Worker or switch DNS until the exact candidate's live response headers and cache behavior have been independently compared.

---

## Step 5: Production verification

A deployment is not considered complete until all of the following are evidenced:

- [ ] Exact approved Git SHA is running on the approved production platform after cutover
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
- [ ] Active production origin/domain health is verified
- [ ] R2 asset delivery and OCR worker resources are verified
- [ ] Flamegraph/performance artifact has been reviewed for the release

---

## Custom domains

Until the approved Vercel cutover, Cloudflare Custom Domains remain the current production origin for the Avenize Worker. Preserve these routes and their rollback capability during candidate validation. The Worker handles:

- `avenize.com` public marketing traffic
- `app.avenize.com` application traffic
- root-to-`/app` application redirect
- application-route redirects from the marketing hostname
- legacy `www.avenize.com` and `avenize.riverwayse.com` redirects

Reconcile equivalent behavior in the Vercel candidate before any production cutover; do not remove the Cloudflare routes until the Vercel path is approved and live verification succeeds.

---

## Troubleshooting

### Existing Cloudflare serving path requires maintenance
- Inspect the Workers Builds result or Wrangler output first.
- Verify the Cloudflare account/zone and Worker configuration without changing production traffic.
- Verify the build environment has the required Vite variables.
- Reproduce `npm run typecheck`, `npm run lint`, `npm run test:unit`, and `npm run build` locally where appropriate.
- Do not treat a Cloudflare repair deployment as authorization to change the long-term Vercel cutover decision.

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
- Vercel production promotion remains approval-gated until Preview, routing, authentication, security and rollback evidence are certified.
