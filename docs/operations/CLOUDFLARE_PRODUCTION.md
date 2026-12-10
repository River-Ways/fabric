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

1. Every branch/PR runs the `verify` job: locked install, typecheck, lint, unit/UI contract tests, localization, brand/UI constitution, and production build (which includes `security:all`).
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

The PR preview workflow remains a separate preview-only mechanism until preview deployment is deliberately moved and validated in CircleCI. It must never target the production Worker or custom domains.

Cloudflare Workers Builds automatic Git-based production deployment remains disabled.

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
