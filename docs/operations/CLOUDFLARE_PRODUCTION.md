# Avenize Cloudflare Production

## Target

- `avenize.com` — public marketing site
- `app.avenize.com` — authenticated application
- `assets.avenize.com` — Cloudflare R2 asset/OCR origin
- Supabase — database, auth, edge functions and data services
- Vercel — not a production serving dependency

## Worker

`wrangler.jsonc` deploys the static Vite build from `dist` through the authoritative `cloudflare/worker.ts` entrypoint.
The Worker provides SPA fallback, host-aware canonical redirects, app noindex/cache policy, and baseline security headers.

The deployed Worker name is `avenize`. Keep this name aligned with `wrangler.jsonc`, the promotion workflow and production verification scripts.

## Required Cloudflare configuration

1. The `avenize.com` zone must be active in Cloudflare.
2. Deploy the `avenize` Worker using the controlled production promotion workflow and the `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` secrets in the production environment.
3. Route the apex and `app` host to the Worker through Cloudflare Custom Domains. Keep the marketing and application hostnames distinct at the application layer.
4. Keep `assets.avenize.com` mapped to the R2 bucket that contains the Tesseract assets under `/tesseract/`.
5. Verify HTTPS, DNS, CORS and the browser GET/worker fetch contract before the first production promotion.

## Release process

Production deployment is deliberately manual through `.github/workflows/cloudflare-production.yml`.
The operator must run it from `main` and type `PROMOTE` to start a deployment. This prevents ordinary branch activity from becoming production traffic.

Cloudflare Workers Builds is **not** the current production trigger. Do not enable automatic Git-based production deploys unless the release-control policy is intentionally changed.

## Smoke checks after cutover

- `https://avenize.com/` returns the marketing page.
- `https://app.avenize.com/` redirects to `/app` and is `noindex`.
- Marketing `/signup`, `/login`, `/onboarding` and other application paths canonicalize to the app host; the browser-level `/signup` interaction can still open the pre-signup flow before the app transition.
- Pricing/CTA events remain gated by the configured Meta Pixel ID.
- `https://assets.avenize.com/tesseract/worker.min.js` and the WASM/language assets return successfully with browser-safe CORS.
- No production route depends on Vercel.

## Crawl surface and live verification

The source files `public/robots.txt` and `public/sitemap.xml` build into
`dist/`. A Cloudflare-managed robots file can be composed with or replace
the repository file, so release verification must inspect the bytes actually
served rather than trusting the build output.

Browser-rendered live verification on 2026-12-09 confirmed:

- `https://avenize.com/` and `/security` load.
- `https://app.avenize.com/login` loads and is marked `noindex, nofollow`.
- `/robots.txt` and `/sitemap.xml` return their content; the robots response
  includes the private-app exclusion and sitemap directive.

The previous plain Node `fetch` probe received Cloudflare Managed Challenge
responses (HTTP 403) because it does not execute browser challenge logic. That
is not evidence that a real visitor is blocked. The production security probe
now uses Chromium and only passes after the browser observes the actual Worker
response, required security headers, app login policy, and public crawl files.
A challenge that Chromium cannot complete remains a hard failure. Do not
disable Cloudflare protections or add a broad verifier bypass to make the gate
green.

## Current cutover state

The public marketing and app login surfaces are reachable in a real browser.
This does not by itself certify the deployed Worker revision, authenticated
customer workflows, database migration state, or production security headers.
Those remain mandatory outputs of the controlled production promotion and
Customer One certification.

## Mandatory GitHub release enforcement

The repository's active `Protect main` ruleset currently requires one approving
review but has no required status checks. The repository code cannot change that
account-level setting. Before treating the pipeline as enforced, edit
**Settings → Rules → Rulesets → Protect main** and add this single required
status check:

- `Avenize Release Evidence` (GitHub Actions)

That check waits for the exact PR head SHA and fails closed unless all of these
workflows complete successfully:

- CI (typecheck, lint, unit tests, database migration/RLS tests, UX and build)
- Schema Drift Check
- Avenize Cloudflare PR Preview
- Avenize Operationalization
- Avenize Launch Security
- ASAL-5 Security Gate
- Avenize Brand Constitution
- UX Tests
- Dependency Review
- Avenize Chain Verification
- Capability Foundation Gate

Do not mark this check optional and do not add a bypass actor. Keep the existing
one-approval requirement. If the required check is not selectable yet, push a
PR so GitHub registers its first run, then return to the ruleset and select it.

The production workflow independently re-checks that the deployed main commit
is the merge commit of a merged PR and that the same PR head has successful
release evidence. It then performs typecheck, unit tests, localization,
deployment-environment validation, Cloudflare build verification and live
post-deploy probes. It remains manual and requires the protected `production`
environment plus the operator's `PROMOTE` confirmation.

Mobile store builds, acquisition/ads evidence and real-customer acceptance are
separate launch certifications, not a reason to weaken security or silently
mark a web deployment as fully launch-certified. They must remain explicitly
blocked from the capabilities they govern until their own evidence passes.

The same repository owner must also configure **Settings → Environments →
production**:

- Add at least one required reviewer (preferably a reviewer other than the
  person who initiated the deployment).
- Restrict deployment branches to `main`.
- Keep production Cloudflare and Supabase build variables scoped to this
  environment; do not place privileged service-role credentials in Vite
  variables.
- Do not enable administrator bypass for routine deployment approvals.

The workflow's `environment: production` declaration only attaches the job to
that environment; it does not create reviewer protection by itself.
