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
3. A human with CircleCI project access must explicitly approve that gate. No PR, push, or successful build deploys production automatically.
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

The GitHub Actions CI workflow now retains only specialized database migration/RLS, Deno Edge Functions, browser UX and E2E suites that have not yet moved to CircleCI; duplicate typecheck/lint/unit/build jobs were removed. The PR preview workflow remains a separate preview-only mechanism until preview deployment is deliberately moved and validated in CircleCI. It must never target the production Worker or custom domains.

Cloudflare Workers Builds automatic Git-based production deployment remains disabled.

## Production target reconciliation (required before first CircleCI release)

A read-only Cloudflare account inspection on 2026-12-10 found that both
`avenize.com/*` and `app.avenize.com/*` were routed to the existing Worker
`fabric`. A separate Worker named `avenize` existed, but no Worker custom
domains were attached to it. The repository's `wrangler.jsonc` declares
`avenize` as the intended production Worker.

The CircleCI production job now runs
`npm run verify:cloudflare-target` before Wrangler. It fails closed unless
both production hostnames route to or are attached as custom domains to the
Worker named in `wrangler.jsonc`. This prevents a green build from publishing
to an unattached Worker while the live hostnames continue serving another one.

Before the first CircleCI production release, an operator must reconcile this
difference deliberately. Confirm which Worker is the intended production
owner, plan the hostname cutover, and verify the exact routes/custom domains.
Do not remove the existing `fabric` routes or attach the domains to `avenize`
as an unattended CI side effect.

The protected CircleCI context must provide:
- `CLOUDFLARE_API_TOKEN` with the least privileges needed to read the zone,
  Worker domains and Worker routes, and deploy the existing Worker.
- `CLOUDFLARE_ACCOUNT_ID` for the intended account.
- `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` for the intended
  production Supabase project.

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
verified route owner. While the live routes still point to `fabric`, do not
run this command against `avenize`; rollback must target the actual routed
Worker. After explicit operator approval, run:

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
3. Route the apex and `app` host to the Worker through Cloudflare Custom Domains. Keep the marketing and application hostnames distinct at the application layer.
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
