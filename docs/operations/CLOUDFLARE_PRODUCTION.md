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

### Reading the verifier output

`scripts/verify-cloudflare-production.mjs` is the single automated gate for the
checks above and is run by the promotion workflow as its final step.

- Without `VERIFY_CLOUDFLARE_LIVE=1` it only checks configuration and reports
  `OPEN - CONFIGURATION VERIFIED, PRODUCTION NOT VERIFIED`. A configuration pass
  is not production verification.
- With `VERIFY_CLOUDFLARE_LIVE=1` it probes the deployed hosts. Any genuine
  failure reports `FAIL` and fails the run.
- If Cloudflare's bot management challenges the request it reports `BLOCKED`
  (detected via the `cf-mitigated: challenge` header or a challenge
  interstitial). `BLOCKED` is **not** a pass — the check was never verified.
  Running the probes from CI or a script commonly produces this. Either
  allowlist the verifier in Cloudflare, or confirm the hosts manually in a real
  browser session and record that as the verification. Do not treat a challenge
  response as evidence that the application is broken, and do not treat it as
  evidence that it works.

## Current cutover state

Public DNS for `avenize.com`, `app.avenize.com` and `assets.avenize.com` is already proxied through Cloudflare. The source configuration and release workflow are ready, but the Worker attachment, R2 object delivery and live HTTPS smoke checks are not considered complete until the authenticated Cloudflare production connection is used for a controlled promotion.
