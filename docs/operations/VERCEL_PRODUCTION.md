# Avenize Vercel Project (Dormant / Non-Authoritative)

## Platform status

Cloudflare Worker `avenize` is the authoritative production serving path for `avenize.com` and `app.avenize.com`.

The Vercel project `fabric` is not a production deployment target and is currently disabled at repository level:
- `main`, `release/*`, `hotfix/*` and ordinary feature-branch deployments are disabled in `vercel.json`.
- The generic deploy command is guarded and cannot publish to Vercel.
- No Vercel preview is permitted until Avenize has an isolated preview Supabase backend and a separately reviewed preview-auth redirect policy.
- No paid Vercel upgrade is authorized or required for the Cloudflare production path.

The Vercel control plane may continue to show an older deployment or domain aliases. Those do not establish current production traffic and must not be used as release evidence.

## Dormant repository configuration

The repository retains `vercel.json` with the Vite build output, host routing rules and browser-security headers as dormant configuration. These settings are not an instruction to deploy.

The first-party Google Tag Gateway is now served by the Cloudflare Worker at `/metrics/*`. The Vercel `/metrics/*` rewrite has been removed. The legacy `api/metrics.js` function remains in the repository for reference/tests only; production traffic does not depend on it.

## Public client configuration

The browser/native Supabase URL and publishable key are stored in `.env.production`. The publishable key is designed to be public. Never place service-role, payment-provider, email-provider or other privileged credentials in this file.

If Vercel previews are ever re-enabled, they must use a dedicated non-production Supabase project, separate auth callback allowlists and explicit data isolation. Do not point arbitrary feature previews at production customer data.

## Release policy

- Production releases go only through `.github/workflows/cloudflare-production.yml` from `main` with explicit `PROMOTE` confirmation.
- Do not use Vercel deployment as a substitute for Cloudflare promotion.
- Do not re-enable Vercel deployments until a separate preview backend and browser QA route are approved.
- Do not purchase a Vercel plan upgrade to work around build-rate limits; the current production serving path does not require it.
