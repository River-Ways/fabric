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

## Release path

CircleCI is the normal verification and controlled production-release orchestrator:

1. Every branch/PR runs CircleCI verification: locked install, typecheck, lint, unit/UI contract tests, localization, brand/UI constitution, agent/design/session/schema regression contracts, and production build (which includes `security:all`). Python contracts run in parallel with the Node job.
2. A commit reaching `main` must pass `verify` before the `approve-production` gate appears.
3. A human with CircleCI project access must explicitly approve the CircleCI deployment job. **This does not currently control the separate Cloudflare Workers Builds trigger**, which was observed enabled on `main` on 2026-12-21; the automatic trigger must be reconciled before any merge.
4. The `deploy-production` job runs only on `main`, uses the `avenize-production` context, validates the required build inputs, runs the existing Cloudflare build/config checks, deploys the exact checked-out commit, and runs live smoke checks.

### One-time CircleCI context setup

Create a CircleCI context named `avenize-production` and add these environment variables to it:

- `CLOUDFLARE_API_TOKEN` — scoped to the required Workers deployment permissions.
- `CLOUDFLARE_ACCOUNT_ID` — the intended Cloudflare account.
- `VITE_SUPABASE_URL` — the production Supabase project URL.
- `VITE_SUPABASE_ANON_KEY` — the publishable/anon client key (not a service-role key).

Do not put secrets in the repository, commit messages, build artifacts, or PR comments. Do not use the production context on ordinary verification jobs or PR previews.

### Existing GitHub Actions workflows

The existing `.github/workflows/cloudflare-production.yml` remains a manually triggered fallback while the CircleCI context and first controlled CircleCI promotion are being verified. It is not an automatic deployment trigger. After CircleCI's controlled path has been proven end-to-end, retire the duplicate fallback so there is one routine production release path.

The GitHub Actions CI workflow now retains only specialized database migration/RLS, Deno Edge Functions, browser UX and E2E suites that have not yet moved to CircleCI; duplicate typecheck/lint/unit/build jobs were removed. The PR preview workflow remains a separate preview-only mechanism until preview deployment is deliberately moved and validated in CircleCI. It must never target the production Worker or production Worker Routes.

**Live Cloudflare account state — read-only inspection, 2026-12-21:** the Avenize Worker Build has `auto_build_enabled: true` on branch `main`, `build_command: npm run build`, `deploy_command: npx wrangler deploy`, and no production `VITE_SUPABASE_URL` or `VITE_SUPABASE_ANON_KEY` variables. This is an active automatic production build/deploy path, contrary to the controlled CircleCI-only policy described above. It also bypasses `verify:cloudflare-build` and `verify:cloudflare-config`. Do not merge to `main` or initiate a production build until an operator either disables this automatic trigger or corrects its build command, production variables and fail-closed artifact checks.

## Production target reconciliation (read-only findings, 2026-12-21)

The current Cloudflare account inspection confirmed:

- Existing Worker Routes `avenize.com/*` and `app.avenize.com/*` both target the Worker named `avenize`.
- The `avenize` Worker has no Custom Domains attached.
- The DNS records for the two hostnames are already proxied through Cloudflare. Preserve them; do not replace them with new Custom Domain bindings.
- The production Worker Build is configured for branch `main`, with automatic builds enabled, `npm run build` as the build command, `npx wrangler deploy` as the deploy command, and no production Vite Supabase variables.
- The source client falls back to `placeholder.supabase.co` when those build variables are absent. The current build command does not run `verify:cloudflare-build`, so it can publish an unusable bundle.

The 2026-12-03 build log reported Cloudflare error 100117 while configuring Custom Domains over externally managed DNS. The deployment history nevertheless shows Worker version 3 received 100% traffic at 14:21 UTC on that date. A failed build status is therefore not proof that no version reached users.

The repository now declares the existing Worker Routes rather than Custom Domains. Its Wrangler Preview configuration includes the required empty `previews` block and explicitly sets `preview_urls: false`; do not enable public Preview URLs without a reviewed access-control plan.

### Required operator actions before the next production release

1. Reconcile the live Workers Build configuration with the controlled release policy. Do not assume CircleCI approval gates Cloudflare's separate automatic main-branch build.
2. Configure the production `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` using the approved production Supabase project and its publishable key only.
3. Change the Workers Build command so the build runs the repository's artifact verifier and Cloudflare config verifier before `wrangler deploy`.
4. Keep automatic deployment paused until the build variables and verification command are confirmed; then perform a separately approved production release.
5. Verify the deployed Worker version and both Worker Routes after promotion.

No DNS change, Worker route change, build-variable update, secret change, production deployment or migration was performed during this inspection.

## Acquisition readiness certification

The acquisition-readiness evidence gate is deliberately operator-invoked after
CircleCI has completed successfully. The GitHub workflow accepts a full commit
SHA, verifies both `ci/circleci: verify` and
`ci/circleci: python-contracts` commit statuses for that exact SHA, and only
then runs `npm run avenize:ads-readiness`. It is not a per-PR or per-push
check and does not treat GitHub Actions as the CI authority.

## Release identity

Every production build writes `dist/release.json` with the application name,
exact Git commit SHA and build timestamp. The artifact verifier checks that the
manifest matches `VITE_GIT_SHA` before upload. After promotion, the live
verifier fetches `https://avenize.com/release.json` and requires its commit to
match `CIRCLE_SHA1`. This catches stale routes, deployment to the wrong Worker,
or a successful upload that did not become the version serving the public host.

## Rollback procedure

Cloudflare keeps recent Worker versions and supports an operator-triggered
rollback. First identify the Worker currently serving the production routes and
a known-good deployed version in the Cloudflare Workers dashboard or with
`wrangler deployments list`. The command below applies only after the
production target reconciliation above has established `avenize` as the
verified route owner. The live routes now point to `avenize`; re-read the current route and deployment state before rollback, and never roll back an unverified Worker. After explicit operator approval, run:

```sh
npx wrangler@4.133.0 rollback <KNOWN_GOOD_VERSION_ID> --name avenize --config wrangler.jsonc
```

Verify the marketing and app smoke checks after the rollback. A Worker rollback
does **not** roll back Supabase data, database migrations, R2 objects, or other
connected resources. Database changes must remain backward-compatible with the
previous application version; use expand/contract migrations and a separate
data-recovery procedure where required. Also account for cached pages requesting
assets from the newer version during Cloudflare propagation.

## Required Cloudflare configuration

1. The `avenize.com` zone must be active in Cloudflare.
2. The production Worker uses the `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` values stored in the protected CircleCI context.
3. Route the apex and `app` host to the Worker through the existing Cloudflare Worker Routes `avenize.com/*` and `app.avenize.com/*`. Keep the marketing and application hostnames distinct at the application layer; retain the current proxied DNS records.
4. Keep `assets.avenize.com` mapped to the R2 bucket that contains the Tesseract assets under `/tesseract/`.
5. Verify HTTPS, DNS, CORS and the browser GET/worker fetch contract before the first production promotion.

## Smoke checks after cutover

- `https://avenize.com/` returns the marketing page.
- `https://app.avenize.com/` redirects to `/app` and is `noindex`.
- Marketing `/signup`, `/login`, `/onboarding` and other application paths canonicalize to the app host; the browser-level `/signup` interaction can still open the pre-signup flow before the app transition.
- Pricing/CTA events remain gated by the configured Meta Pixel ID.
- `https://assets.avenize.com/tesseract/worker.min.js` and the WASM/language assets return successfully with browser-safe CORS.
- No production route depends on Vercel.

## Crawl surface

`public/robots.txt`, `public/sitemap.xml` and `public/llms.txt` build into
`dist/` and are served as static assets. Two things can override them without
any code error:

1. A Cloudflare-managed `robots.txt` (the Content Signals feature) replaces the
   repository file entirely. Observed live: the served file had none of the
   repository directives, no `Disallow: /app`, and no `Sitemap:` line.
2. A Cloudflare Managed Challenge returns an HTML challenge for public
   documents. `robots.txt` is exempt from the challenge; `sitemap.xml` and
   `llms.txt` are not.

Both are Cloudflare-side settings and cannot be corrected from the repository.
`scripts/verify-cloudflare-production.mjs` asserts the repository crawl surface
and, live, asserts that `/sitemap.xml` returns 200 and that the served
`robots.txt` is the repository file. A regression is a failing check rather
than a silent loss of crawlability.

Required Cloudflare-side actions before launch certification:

- Stop overriding `robots.txt` for the `avenize.com` zone, or reproduce the
  repository file including the `Sitemap:` directive.
- Exempt `/sitemap.xml`, `/llms.txt` and `/robots.txt` from the Managed
  Challenge, or place a verifier allowlist in front of them.
- Let search and answer engine crawlers reach the public marketing pages. A
  challenge on the marketing HTML blocks indexing and AI answer engines.

## Current cutover state

The source release path is configured for a human-approved CircleCI promotion,
but the protected CircleCI context and first controlled promotion still need
operator setup/verification. No production deployment is implied by a passing
CI check or by merging a PR.

Historical live probes on 2026-10-08 returned `HTTP 403` with
`cf-mitigated: challenge`. Treat this as a historical observation, not a
current status claim. The live smoke job will distinguish an external
Cloudflare challenge from a repository defect.
