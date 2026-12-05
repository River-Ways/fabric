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

The live routed Worker is `fabric` (a legacy internal name). Keep `wrangler.jsonc`, the promotion workflow and production verification scripts aligned with `fabric`; do not rename or move the live routes as part of an ordinary release.

## Required Cloudflare configuration

1. The `avenize.com` zone must be active in Cloudflare.
2. Deploy the existing `fabric` Worker using the controlled production promotion workflow and the `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` secrets in the production environment.
3. Preserve the existing `avenize.com/*` and `app.avenize.com/*` Cloudflare Worker routes on `fabric`. Keep the marketing and application hostnames distinct at the application layer.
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

The repository files `public/robots.txt`, `public/sitemap.xml` and
`public/llms.txt` build into `dist/` and are served as static assets.

Live checks on 2026-12-04 confirmed:

- `https://avenize.com/robots.txt` returns 200. Cloudflare Content Signals
  appends its managed crawler directives, while the served file also includes
  Avenize's private-surface exclusions and the sitemap directive.
- `https://avenize.com/sitemap.xml` returns 200 and contains 50 public URLs.
- `https://avenize.com/llms.txt` returns 200. Its content was last reviewed
  2026-10-16 and must be reconciled with the final Customer One feature set
  before the next marketing release.
- `https://www.avenize.com/` resolves to the canonical apex marketing host.
- `https://app.avenize.com/` presents the expected unauthenticated
  login-required boundary. The same-origin Tesseract worker is reachable at
  `https://app.avenize.com/tesseract/worker.min.js`.

GitHub-hosted release probes still receive Cloudflare Managed Challenge
responses (403) for some public and app URLs. This is an external verification
blocker, not proof that the site is unavailable to customers. Do not disable
the challenge globally. Before certification, either provide a narrowly scoped
release-verifier allowlist or record an operator browser verification against
the exact release SHA.

## Required Cloudflare-side actions before launch certification

- Keep the Managed Challenge enabled for ordinary traffic; allow only the
  authenticated release verifier or use a recorded operator browser check.
- Recheck `robots.txt`, `sitemap.xml` and `llms.txt` after every production
  promotion, because Cloudflare Content Signals can alter the served crawler
  directives independently of the repository.
- Refresh `llms.txt` after Customer One feature acceptance so it does not
  advertise capabilities that have not been verified live.

## Current cutover state

Cloudflare API inspection on 2026-12-04 found the `fabric` Worker owns the live `avenize.com/*` and `app.avenize.com/*` routes; its latest deployment was 2026-11-13. A separate `avenize` Worker has deployments through 2026-12-03 but no routes or workers.dev exposure, so it is not serving customer traffic. `wrangler.jsonc`, the production verifier, and release workflow now target `fabric` and preserve the existing routes. Do not delete the unrouted `avenize` Worker or move production routes as part of this source-only correction. R2 object delivery and live HTTPS release-SHA verification remain unverified until a controlled promotion and post-deploy verification.

As observed on 2026-10-08, every live probe of all three hosts returns
`HTTP 403` with `cf-mitigated: challenge`. Production is therefore shielded
rather than served: the Worker cannot be observed, and the crawl surface above
is degraded. This is an external (Cloudflare account) blocker, not a repository
defect — the verifier separates the two and exits `2` for the external case.
