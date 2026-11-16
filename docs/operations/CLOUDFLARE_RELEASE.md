# Avenize Cloudflare Production Release

Avenize production web traffic is served from Cloudflare. Vercel Git production deployments are disabled in `vercel.json`.

## Production hosts

- `https://avenize.com` — public marketing site
- `https://app.avenize.com` — application
- `https://assets.avenize.com` — Cloudflare R2 assets/OCR

## Worker configuration

`wrangler.jsonc` is the source of truth for the `fabric` Worker. It uses `cloudflare/worker.ts` as the single entrypoint, serves the Vite `dist` directory as Workers Static Assets, enables SPA fallback routing, and binds the existing proxied hostnames with zone-scoped Worker Routes (`avenize.com/*` and `app.avenize.com/*`).

These are Worker Routes in front of the zone's existing proxied DNS records, not Custom Domains. The repository therefore does not create or replace DNS records during deployment.

## Controlled production deployment

Production promotion uses the controlled GitHub Actions promotion workflow from the approved `main` branch. Cloudflare remains the authoritative runtime and Worker deployment target.

- Source branch: `main`
- Node: 24.18 (pinned by `.nvmrc`)
- Build command: `npm run build`
- Deploy command: `npx wrangler@4.133.0 deploy --config wrangler.jsonc`
- Wrangler version is pinned by `package.json`

The repository's authoritative production workflow is `.github/workflows/cloudflare-production.yml`. It requires an explicit `PROMOTE` confirmation, enforces `main`, deploys with the pinned Wrangler version, and then runs the live production verification gate.

Do not add a second production deployment workflow. The controlled GitHub Actions promotion workflow is the documented production path. The connected Cloudflare account was read on 2026-11-16 and reports `auto_build_enabled: true` with a `main`-branch trigger, which conflicts with that policy. Disable automatic production builds in Cloudflare account settings before relying on manual-only promotion; this source change does not alter that account setting.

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
10. Cloudflare Worker, DNS, Worker Route and R2 smoke checks pass.

Do not deploy a branch as a substitute for the approved release SHA.

## Domain verification

After verifying the Worker Routes and existing proxied DNS records in Cloudflare, verify:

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

Vercel remains available only as a disabled legacy connection. It is not a production serving or automatic deployment target for Avenize.