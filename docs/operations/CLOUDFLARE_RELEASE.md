# Avenize Cloudflare Production Release

Avenize production web traffic is served from Cloudflare. Vercel Git production deployments are disabled in `vercel.json`.

## Production hosts

- `https://avenize.com` — public marketing site
- `https://app.avenize.com` — application
- `https://assets.avenize.com` — Cloudflare R2 assets/OCR

## Worker configuration

`wrangler.jsonc` is the source of truth for the `avenize` Worker. It uses `cloudflare/worker.ts` as the single entrypoint, serves the Vite `dist` directory as Workers Static Assets, enables SPA fallback routing, and attaches Custom Domains for the marketing and app hostnames.

Cloudflare Custom Domains are the production origin for the Worker. The repository therefore does not recreate the old Vercel host routing in the production path.

## Controlled production deployment

Production promotion uses the controlled GitHub Actions promotion workflow from the approved `main` branch. Cloudflare remains the authoritative runtime and Worker deployment target.

- Source branch: `main`
- Node: 24.18 (pinned by `.nvmrc`)
- Build command: `npm run build`
- Deploy command: `npx wrangler@4.133.0 deploy --config wrangler.jsonc`
- Wrangler version is pinned by `package.json`

The repository's authoritative production workflow is `.github/workflows/cloudflare-production.yml`. It requires an explicit `PROMOTE` confirmation, enforces `main`, deploys with the pinned Wrangler version, and then runs the live production verification gate.

Do not add a second production deployment workflow. Production should have one authoritative Cloudflare Workers Builds trigger.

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

Vercel project `fabric` is connected to the repository and has verified `avenize.com` and `app.avenize.com` domains. Its main-branch Git deployments are disabled in `vercel.json`; the latest recorded Vercel Production deployment is from an older main commit. A separate `fabric-live` project is also linked to the repository but has no Avenize domains or configured project environment variables. Do not treat either project as the active production request handler until its exact-SHA deployment and route behavior are verified.

Live Cloudflare API inspection on 2026-12-29 confirms the `avenize` Worker is deployed at 100% and active on both production host routes. Cloudflare DNS records are proxied and point at Vercel DNS infrastructure, but the Worker routes intercept both hosts and serve through the Worker's `ASSETS` binding. Therefore Cloudflare Worker is the current request handler; Vercel is not yet proven to serve production traffic.

The intended next architecture is to validate Vercel as the app-hosting target, retaining Cloudflare only for explicitly selected DNS/edge/security functions. Do not remove Worker routes or change DNS until Vercel Preview, host routing, auth, billing callbacks, assets, SEO/crawler behavior, security headers, monitoring and rollback have passed an exact-SHA acceptance gate. The current Cloudflare production path remains authoritative until a controlled, reversible cutover is separately approved.