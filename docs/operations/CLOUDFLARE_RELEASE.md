# Avenize Cloudflare Production Release

Avenize production web traffic is served from Cloudflare. Vercel Git production deployments are disabled in `vercel.json`.

## Production hosts

- `https://avenize.com` — public marketing site
- `https://app.avenize.com` — application
- `https://assets.avenize.com` — Cloudflare R2 assets/OCR

## Worker configuration

`wrangler.jsonc` is the source of truth for the `fabric` Worker. It uses `cloudflare/worker.ts` as the single entrypoint, serves the Vite `dist` directory as Workers Static Assets, enables SPA fallback routing, and binds the existing proxied hostnames with zone-scoped Worker Routes (`avenize.com/*` and `app.avenize.com/*`).

These are Worker Routes in front of the zone's existing proxied DNS records, not Custom Domains. The repository therefore does not create or replace DNS records during deployment.

## CSP and Web Analytics

The Worker CSP permits the exact Cloudflare Web Analytics beacon URL (`https://static.cloudflareinsights.com/beacon.min.js`) and keeps `script-src-attr 'none'`; `connect-src` includes `'self'` for the proxied `/cdn-cgi/rum` endpoint. Do not add `unsafe-inline` to `script-src`.

Executable scripts and style blocks in static HTML are external same-origin assets. JSON-LD script blocks remain inline as non-executable structured data. `scripts/check_csp_inline_scripts.mjs` scans root and public HTML for executable inline scripts, inline style blocks, inline event handlers and `javascript:` URLs. `tests/frontend/lib/workerCsp.test.ts` verifies the Worker policy and external asset contract.

## Pull request previews

Pull request previews are disposable Workers named `avenize-pr-<number>`, deployed with `wrangler.preview.jsonc` and removed when the PR closes. They are not production Worker releases and do not use production routes.

The preview workflow targets the GitHub Environment `preview` and requires dedicated `VITE_SUPABASE_PREVIEW_URL` and `VITE_SUPABASE_PREVIEW_ANON_KEY` secrets. Its preflight compares the preview project URL with the repository's production Supabase URL and fails if they match or if the preview secrets are missing. Never reuse production Supabase credentials for a preview. The preview Worker uses the isolated test project only.

## Controlled production deployment

Production promotion uses the controlled GitHub Actions promotion workflow from the approved `main` branch. Cloudflare remains the authoritative runtime and Worker deployment target.

- Source branch: `main`
- Node: 24.18 (pinned by `.nvmrc`)
- Build command: `npm run build`
- Deploy command: `npx wrangler@4.133.0 deploy --config wrangler.jsonc`
- Wrangler version is pinned by `package.json`

The repository's authoritative production workflow is `.github/workflows/cloudflare-production.yml`. It requires an explicit `PROMOTE` confirmation, enforces `main`, deploys with the pinned Wrangler version, and then runs the live production verification gate.

Do not add a second production deployment workflow. The connected Cloudflare Workers Build trigger still runs on `main`, but its deploy command is set to `npx wrangler versions upload`. Automatic builds therefore create a version without promoting it to the active deployment. The controlled GitHub Actions promotion workflow remains the only approved production activation path.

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