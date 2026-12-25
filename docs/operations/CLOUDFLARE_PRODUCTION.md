# Avenize Cloudflare Production (Primary)

> **Platform status:** Cloudflare Worker `avenize` is the verified production serving path for `avenize.com` and `app.avenize.com`. Vercel is a non-authoritative build/preview project; its deployment badges do not establish production traffic.

## Live routing evidence — read-only check 2026-12-25

- Worker: `avenize`.
- Active deployment: `697a1cde-4a00-4694-bebe-f31b7da4645e`.
- Active version: `e3a2c267-de0b-47aa-b393-89bf5c53d5e7`, version number 3, 100% traffic.
- Deployment timestamp: `2026-12-03T14:21:19Z`.
- Active Cloudflare routes: `avenize.com/*` and `app.avenize.com/*`.
- Worker has an `ASSETS` binding serving the built `dist` artifact.
- No DNS cutover is required for the next Worker release; preserve the existing proxied records and route attachments.
- The deployed Worker source manifest predates the new buyer-intent guides and searchable answers library. The repository candidate must be reviewed, built and promoted before those assets become live.



## Target (fallback only)

- `avenize.com` — public marketing site
- `app.avenize.com` — authenticated application
- `assets.avenize.com` — legacy Cloudflare asset/OCR origin
- Supabase — database, auth, edge functions and data services
- Vercel — intended primary web serving platform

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

Fallback Cloudflare deployment remains deliberately manual through `.github/workflows/cloudflare-production.yml`.
The operator must run it from `main` and type `PROMOTE` to start a deployment. This prevents ordinary branch activity from becoming production traffic.

Cloudflare Workers Builds is **not** the current production trigger. Do not enable automatic Git-based production deploys unless the release-control policy is intentionally changed.

## Smoke checks after cutover

- `https://avenize.com/` returns the marketing page.
- `https://app.avenize.com/` redirects to `/app` and is `noindex`.
- Marketing `/signup`, `/login`, `/onboarding` and other application paths canonicalize to the app host; the browser-level `/signup` interaction can still open the pre-signup flow before the app transition.
- Pricing/CTA events remain gated by the configured Meta Pixel ID.
- `https://assets.avenize.com/tesseract/worker.min.js` and the WASM/language assets return successfully with browser-safe CORS.
- This fallback path must not be treated as proof that the Vercel candidate is production-ready.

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

## Current production and remaining verification

The Worker attachment is live and receives 100% of traffic on the apex and app routes. The deployed version is older than the current repository candidate and must be replaced only through the controlled promotion workflow.

The last documented public probe (2026-10-08) returned `HTTP 403` with `cf-mitigated: challenge`. The current Worker route state is now confirmed through Cloudflare's API, but the public rendered page, robots/sitemap/llms crawl surface and signup journey have not been re-tested in a browser in this session. Do not mark those checks passed until a browser QA run completes.

The production workflow remains manual and main-only. It runs the deploy-env preflight, typecheck, unit tests, localization gate, build-integrity verification, Worker deployment and live post-deploy verifier. A red live-verification result means deployed-but-unverified, not successful release.

