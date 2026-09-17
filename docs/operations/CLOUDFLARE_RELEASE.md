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

Production promotion is intentionally manual through `.github/workflows/cloudflare-production.yml`.

- Source branch: `main`
- Confirmation input: `PROMOTE`
- Node: 24
- Build command: `npm run build`
- Configuration verifier: `node scripts/verify-cloudflare-production.mjs`
- Deploy command: `npx --yes wrangler@4.133.0 deploy --config wrangler.jsonc`

The Cloudflare API token and account ID are stored only as GitHub production-environment secrets. Routine branch activity must not become production traffic.

Cloudflare Workers Builds automatic Git deployment is deliberately not enabled for this release path.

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