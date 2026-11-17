# Avenize Cloudflare Production Release

Avenize production web traffic is served from Cloudflare. Vercel Git production deployments are disabled in `vercel.json`.

## Production hosts

- `https://avenize.com` — public marketing site
- `https://app.avenize.com` — application
- `https://assets.avenize.com` — Cloudflare R2 assets/OCR

## Worker configuration

`wrangler.jsonc` is the source of truth for the existing `fabric` Worker. It uses `cloudflare/worker.ts` as the single entrypoint, serves the Vite `dist` directory as Workers Static Assets, enables SPA fallback routing, and declares the existing zone routes `avenize.com/*` and `app.avenize.com/*`. This deliberately preserves the live route-based setup; converting these hostnames to Custom Domains would require a separate DNS and route migration.

Cloudflare Worker Routes are the production origin for the Worker. The live zone already routes both host patterns to `fabric`; the repository preserves that arrangement and does not create a parallel Custom Domain.

## Controlled production deployment

Production promotion uses the controlled GitHub Actions promotion workflow from the approved `main` branch. Cloudflare remains the authoritative runtime and Worker deployment target.

- Source branch: `main`
- Node: 24.18 (pinned by `.nvmrc`)
- Build command: `npm run build`
- Deploy command: `npx wrangler@4.133.0 deploy --config wrangler.jsonc`
- Wrangler version is pinned by `package.json`

The repository's authoritative production workflow is `.github/workflows/cloudflare-production.yml`. It requires an explicit `PROMOTE` confirmation, enforces `main`, deploys with the pinned Wrangler version, and then runs the live production verification gate.

Do not add a second production deployment workflow. The controlled GitHub Actions Cloudflare promotion workflow remains the single production release path.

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
10. Cloudflare Worker route, DNS and R2 smoke checks pass.

Do not deploy a branch as a substitute for the approved release SHA.

## Domain verification

After the approved Worker deployment, verify the existing Worker Routes still target `fabric` and check:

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