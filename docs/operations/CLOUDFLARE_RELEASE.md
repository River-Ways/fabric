# Avenize Cloudflare Production Release

Avenize production web traffic is served from Cloudflare. Vercel Git production deployments are disabled in `vercel.json`.

## Production hosts

- `https://avenize.com` — public marketing site
- `https://app.avenize.com` — application
- `https://assets.avenize.com` — Cloudflare R2 assets/OCR

## Worker configuration

`wrangler.jsonc` is the source of truth for the `avenize` Worker. It uses `cloudflare/worker.ts` as the single entrypoint, serves the Vite `dist` directory as Workers Static Assets, enables SPA fallback routing, and attaches Custom Domains for the marketing and app hostnames.

Cloudflare Custom Domains are the production origin for the Worker. The repository therefore does not recreate the old Vercel host routing in the production path.

## Deployment mechanisms (authoritative)

There is exactly one supported production route. Anything else is unsupported,
and at least one of them can publish a broken build without any gate noticing.

| Mechanism | Status |
|---|---|
| `.github/workflows/cloudflare-production.yml` (manual, typed `PROMOTE`, main only) | **The** production route |
| `npm run deploy:cloudflare` -> `scripts/deploy-production.sh` | The only supported command; runs every gate and records the artifact digest |
| `cloudflare-preview.yml` | Preview only; deploys worker `avenize-pr-<n>`, cannot touch production hosts |
| Bare `npx wrangler deploy` | **Unsupported.** Publishes `dist/` as-is: no build, no verification |
| Cloudflare Workers Builds (dashboard Git deploys) | **Must stay disabled.** See `CLOUDFLARE_PRODUCTION.md` |
| Vercel | Disabled fail-closed (`vercel.json`) |

`CLOUDFLARE_PRODUCTION.md` is the release policy; this document is the procedure.
Where they disagree, the policy wins and this file is wrong.

## Controlled production deployment

Production promotion uses the controlled GitHub Actions promotion workflow from the approved `main` branch. Cloudflare remains the authoritative runtime and Worker deployment target.

- Source branch: `main`
- Node: 24.18 (pinned by `.nvmrc`)
- Build + deploy: `npm run deploy:cloudflare` (build, artifact verification, config verification, deploy)
- Manual wrapper: `scripts/deploy-production.sh` (requires the Supabase and Cloudflare variables; runs the same gates)
- A bare `npx wrangler deploy` is NOT a supported production command: it publishes whatever is in `dist/` with no build and no verification.
- Wrangler version is pinned by `package.json`

The repository's authoritative production workflow is `.github/workflows/cloudflare-production.yml`. It requires an explicit `PROMOTE` confirmation, enforces `main`, deploys with the pinned Wrangler version, and then runs the live production verification gate.

Do not add a second production deployment workflow. Production has exactly one trigger: the manual `cloudflare-production.yml` promotion. Cloudflare Workers Builds (automatic Git-based deploys) must stay disabled, per `CLOUDFLARE_PRODUCTION.md`.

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

Vercel remains available only as a disabled legacy connection. It is not a production serving or automatic deployment target for Avenize.