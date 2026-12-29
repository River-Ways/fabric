# Avenize Cloudflare Production

## Target

- `avenize.com` — public marketing site
- `app.avenize.com` — authenticated application
- `assets.avenize.com` — Cloudflare R2 asset/OCR origin
- Supabase — database, auth, edge functions and data services
- Vercel — project `fabric` has verified custom domains, but the active Cloudflare Worker routes currently intercept both production hostnames; Vercel is not yet validated as the request-serving runtime.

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

## Current cutover state — observed 2026-12-29

The Cloudflare API confirms that Worker `avenize` is deployed at 100% and has active routes for both `avenize.com/*` and `app.avenize.com/*`. It uses the Workers Static Assets `ASSETS` binding. These Worker routes currently handle requests for both public hostnames.

Cloudflare DNS currently has a proxied apex A record pointing to Vercel's published IPv4 address and a proxied `app.avenize.com` CNAME pointing to Vercel DNS. Vercel project `fabric` has both custom domains verified. However, because the Cloudflare Worker routes match both hostnames, DNS records and Vercel domain verification alone do not prove Vercel is serving production requests; the Worker remains the active request handler.

Vercel project `fabric` is on the Hobby plan. Its latest recorded Production deployment is READY but is built from older main commit `2fd226ffe05d0c6a578eda8a07c74a8982887d16`. A second project, `fabric-live`, is linked to the same repository but has no Avenize custom domains or configured project environment variables. Do not delete, rename, or redirect either project until their deployment history, domains, environment configuration and ownership are reconciled.

The current user-directed destination is to validate Vercel as the intended app-hosting platform while preserving Cloudflare's required DNS/security responsibilities. No production cutover is approved by this document. Before a cutover, require an exact-SHA Vercel Preview build, isolated Supabase validation, host-by-host route parity, SEO/crawler and security-header checks, payment callback tests, asset delivery checks, monitoring and a reversible rollback plan. Until those gates pass, retain the active Cloudflare Worker and its routes.

A Vercel Preview deployment for PR #1178 head `e9b8d860eb52a22d4ccafae32130f9e35feef2dd` was not created because the Hobby account's Vercel API deployment quota was exhausted (HTTP 402; retry-after 24 hours). No paid plan or quota increase was requested. GitHub Actions jobs for that exact head were queued at the time of inspection; queued jobs are not certification evidence.
