# Avenize Cloudflare Production Release

Avenize production web traffic is served from Cloudflare. Vercel production deployments are disabled in `vercel.json`.

## Production hosts

- `https://avenize.com` — public marketing site
- `https://app.avenize.com` — application
- `https://assets.avenize.com` — Cloudflare R2 assets/OCR

## Worker configuration

`wrangler.jsonc` is the source of truth for the `avenize` Worker. It serves the Vite `dist` directory as Workers Static Assets, enables SPA fallback routing, and attaches Custom Domains for the marketing and app hostnames.

Cloudflare recommends Custom Domains when the Worker is the application origin. The repository therefore does not recreate the old Vercel host routing in the production path.

## Cloudflare Workers Builds

Preferred production CI/CD is Cloudflare Workers Builds connected to the GitHub repository.

- Repository: `akinsify00511-cpu/fabric`
- Production branch: `main`
- Build command: `npm run build`
- Deploy command: `npx wrangler@4.133.0 deploy`
- Root directory: repository root

The Cloudflare build environment must contain all required Vite build-time variables, including the browser-safe Supabase URL/key and any configured public analytics identifiers.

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
9. real production E2E passes.

Do not deploy a branch as a substitute for the approved release SHA.

## Domain migration

When activating the Worker Custom Domains in Cloudflare, ensure the zone is already active and remove conflicting CNAME records first. Cloudflare can create the Custom Domain DNS records and certificates automatically.

After activation, verify:

```text
avenize.com/
avenize.com/signup
app.avenize.com/
app.avenize.com/login
app.avenize.com/app
assets.avenize.com/tesseract/worker.min.js
```

The expected application root behavior is `app.avenize.com/` → `/app`.

## Vercel

Vercel remains available only as a disabled legacy connection. It is not a production serving or deployment target for Avenize.
