# Avenize Cloudflare Production

## Target

- `avenize.com` — public marketing site
- `app.avenize.com` — authenticated application
- `assets.avenize.com` — Cloudflare R2 asset/OCR origin
- Supabase — database, auth, edge functions and data services
- Vercel — not a production serving dependency

## Worker

`wrangler.jsonc` deploys the static Vite build from `dist` through `cloudflare/worker.ts`.
The Worker provides SPA fallback, host-aware canonical redirects, app noindex/cache policy, and baseline security headers.

## Required Cloudflare configuration

1. The `avenize.com` zone must be active in Cloudflare.
2. The Worker `avenize-web` must be deployed with the `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` GitHub secrets available to the production environment.
3. Route the apex and `app` host to the Worker. Keep the marketing and application hostnames distinct at the application layer.
4. Keep `assets.avenize.com` mapped to the R2 bucket that contains the Tesseract assets under `/tesseract/`.
5. Verify HTTPS, DNS, CORS and the browser GET/worker fetch contract before the first production promotion.

## Release process

Production deployment is deliberately manual through `.github/workflows/cloudflare-production.yml`.
The operator must type `PROMOTE` to start a deployment. This prevents ordinary branch activity from becoming production traffic.

## Smoke checks after cutover

- `https://avenize.com/` returns the marketing page.
- `https://app.avenize.com/` redirects to `/app` and is `noindex`.
- Marketing `/signup` opens the pre-signup flow and then reaches `/signup`.
- Pricing/CTA events remain gated by the configured Meta Pixel ID.
- `https://assets.avenize.com/tesseract/worker.min.js` and the WASM/language assets return successfully with browser-safe CORS.
- No production route depends on Vercel.
