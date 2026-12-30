# Deploying Avenize

## Hosting status — verified 30 December 2026

Avenize has a split hosting state. A Vercel Production deployment exists, but the custom-domain serving path has not been cut over and independently certified.

- **Current custom-domain route:** Cloudflare Worker `avenize` owns `avenize.com/*` and `app.avenize.com/*`, with its static-assets binding and host-aware routing. The active 100% Worker deployment was created on 3 December 2026 (deployment `697a1cde-4a00-4694-bebe-f31b7da4645e`, version `e3a2c267-de0b-47aa-b393-89bf5c53d5e7`).
- **Vercel target:** project `fabric` has a READY Production deployment (`dpl_4xGWs2KoFsSDCkPWydZWrRsnAMSi`) for commit `2fd226ffe05d0c6a578eda8a07c74a8982887d16`; Vercel reports both `avenize.com` and `app.avenize.com` as verified project domains.
- **Important distinction:** Vercel having a READY deployment and verified domain assignments does not prove that visitor traffic reaches it while Cloudflare still owns the custom-domain routes.

Vercel is the selected target for the next production hosting path. The cutover is not complete. Until it is explicitly approved and verified, do not remove Cloudflare routes, change DNS, change Vercel aliases, or deploy a new production version. No such production changes were made in this workstream.

The standard remains **CODE ≠ LOCAL ≠ PREVIEW ≠ LIVE ≠ REAL JOURNEY** until these layers agree.

---

## Architecture

- `avenize.com` — public marketing website
- `app.avenize.com` — authenticated Avenize application
- Cloudflare Worker `avenize` — current custom-domain serving path, static assets, redirects and security headers
- Vercel project `fabric` — selected target for the next production hosting path; PR Preview is already used, but custom-domain cutover is not certified
- `assets.avenize.com` — Cloudflare R2 assets, including self-hosted OCR resources
- Supabase — database, authentication, Edge Functions, Storage and Realtime

Cloudflare's current Workers Static Assets model supports React/Vite SPAs and `single-page-application` routing directly from the Worker configuration.

---

## Prerequisites

1. **GitHub Repository** — approved source is pushed to GitHub.
2. **Supabase Project** — production backend is provisioned and contract-verified.
3. **Cloudflare zone** — `avenize.com` is active in Cloudflare.
4. **Cloudflare Worker** — the `wrangler.jsonc` configuration is connected to the production Worker.
5. **Cloudflare Workers Builds** — preferred CI/CD path for the connected GitHub repository.

---

## Step 1: Cloudflare configuration

The repository contains `wrangler.jsonc` with:

- Worker name `avenize`
- static assets served from `dist`
- SPA fallback routing
- custom domains for `avenize.com` and `app.avenize.com`
- `workers_dev` disabled for production

Production should be connected to Cloudflare using Workers Builds or a tightly scoped Wrangler API token. Do not put Cloudflare credentials in the repository or chat.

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

**Vercel PR Preview** is the validation path for pull requests. It deploys the exact PR SHA to the Vercel Preview target and must never alias a Preview to Production.

The repository's current `npm run deploy` still delegates to Cloudflare because the Cloudflare Worker currently owns the custom-domain routes. That is a legacy/current-serving path, not proof that the requested Vercel cutover has happened. Do not run either provider's Production deployment from this PR.

Before Vercel becomes the Production path, a separate release plan must:
1. Build and verify the exact approved SHA on Vercel.
2. Verify Production-only environment variables and Supabase project binding without exposing values.
3. Decide and document whether Cloudflare remains in front as WAF/proxy or whether the custom domains route directly to Vercel.
4. Change DNS/Worker routes only under explicit production cutover approval.
5. Verify both domains, redirects, authentication callbacks, service-worker/assets, security headers, robots/sitemap, payments and rollback.

Until that cutover is approved and independently verified, preserve the existing Cloudflare routes and do not describe the Vercel deployment as the live custom-domain origin.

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

Cloudflare currently has active Worker routes for:

- `avenize.com/*` public marketing traffic
- `app.avenize.com/*` application traffic

The Worker currently handles host-aware SPA routing, redirects and response security headers. Vercel also lists both hostnames as verified project domains, but that alone does not establish which provider receives visitor traffic.

Do not remove, duplicate or reassign these routes as part of an ordinary code change. During a future cutover, choose one documented serving path and verify the actual DNS/edge/origin chain before changing anything.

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
- A READY Vercel deployment is not sufficient proof of custom-domain cutover while the Cloudflare Worker still owns those routes.
- DNS, Worker custom-domain routes and Vercel Production aliases are protected release actions; change them only with explicit cutover approval and a tested rollback plan.
