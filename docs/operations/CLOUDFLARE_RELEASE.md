# Avenize Legacy Cloudflare Worker Maintenance and Rollback

Avenize's selected application hosting target is Vercel. The existing Cloudflare Worker remains the current production-serving path until an independently verified Vercel cutover is explicitly approved. This runbook is retained only for legacy Worker maintenance and rollback; it is not the default deployment process.

## Production hosts

- `https://avenize.com` — public marketing site
- `https://app.avenize.com` — application
- `https://assets.avenize.com` — Cloudflare R2 assets/OCR

## Worker configuration

`wrangler.jsonc` is the source of truth for the `avenize` Worker. It uses `cloudflare/worker.ts` as the single entrypoint, serves the Vite `dist` directory as Workers Static Assets, enables SPA fallback routing, and attaches Custom Domains for the marketing and app hostnames.

Cloudflare Custom Domains are the production origin for the Worker. The repository therefore does not recreate the old Vercel host routing in the production path.

## Vercel cutover security-header gate

The existing Worker owns CSP, HSTS, framing, referrer, permissions and cache headers. The Vercel candidate must demonstrate equivalent live response headers and cache behavior before the Worker is removed from the serving path. Choose and verify exactly one header owner (Vercel or Cloudflare edge rules) and record `AVENIZE_SECURITY_HEADERS_EVIDENCE=PASS` only after independent review. The Production guard refuses promotion without it.

## Controlled legacy Worker maintenance

Production promotion uses the controlled GitHub Actions promotion workflow from the approved `main` branch. Cloudflare remains the legacy current origin and rollback target until the approved Vercel Production cutover.

- Source branch: `main`
- Node: 24.18 (pinned by `.nvmrc`)
- Build command: `npm run build`
- Deploy command: `npx wrangler@4.133.0 deploy --config wrangler.jsonc`
- Wrangler version is pinned by `package.json`

The legacy Cloudflare workflow `.github/workflows/cloudflare-production.yml` remains manual and requires an explicit `PROMOTE` confirmation. Use it only for an approved emergency repair or rollback of the current Worker. Normal application deployment uses Vercel Preview; Production promotion is separately guarded by `scripts/guarded-vercel-production-deploy.mjs`.

Do not use this legacy Worker workflow as the normal release path. Vercel is the selected hosting target; automatic Production deployment from `main` remains disabled until a manual, approved promotion.

## Release gate

A release is eligible for production only after:

1. typecheck and lint pass;
2. unit tests pass;
3. marketing smoke passes;
4. flamegraph is generated and reviewed;
5. Lighthouse/performance checks are reviewed;
6. native store static checks pass except explicitly documented console-side items;
7. Supabase production contract certification passes;
8. payment/email checks pass;
9. real production E2E passes;
10. Cloudflare Worker, DNS, Custom Domain and R2 smoke checks pass.

Do not deploy a branch as a substitute for the approved release SHA.

## Domain verification

After activating the Worker Custom Domains in Cloudflare, verify:

```text
https://avenize.com/
https://avenize.com/signup
https://app.avenize.com/
https://app.avenize.com/login
https://app.avenize.com/app
https://assets.avenize.com/tesseract/worker.min.js
```

Expected routing includes `app.avenize.com/` → `/app`, marketing authentication routes → `app.avenize.com`, and legacy host redirects → `avenize.com`.

## Vercel

Vercel is the selected application hosting target. Its Preview path is the default deploy target; Production promotion is manual, approval-gated and not yet authorized.