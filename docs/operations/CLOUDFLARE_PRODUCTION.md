# Avenize Cloudflare Production (Authoritative)

## Platform status

Cloudflare Worker `avenize` is the authoritative production serving path for `avenize.com` and `app.avenize.com`. The active Cloudflare routes attach both custom domains to the Worker and serve the Vite build through its `ASSETS` binding.

Read-only Cloudflare evidence recorded 2026-12-25:
- Worker: `avenize`.
- Active deployment: `697a1cde-4a00-4694-bebe-f31b7da4645e`.
- Active version: `e3a2c267-de0b-47aa-b393-89bf5c53d5e7`, version 3, 100% traffic.
- Active routes: `avenize.com/*` and `app.avenize.com/*`.
- The active production Worker predates the current repository candidate. The candidate is not deployed.

No DNS cutover is required for the next Worker release. Preserve the existing proxied DNS records and custom-domain attachments.

## Production request routing

- Apex marketing pages and the searchable `/answers` library are served as pre-rendered static assets.
- `app.avenize.com` serves the authenticated SPA shell and is marked `noindex, nofollow`.
- App/auth routes requested on the marketing host redirect to the app host.
- Unknown marketing paths return real 404 responses rather than SPA-shell soft 404s.
- Hashed assets are immutable; app/auth responses are private and non-cacheable.
- The Worker adds baseline security headers and the consent-gated analytics origins to CSP.

## First-party measurement gateway

The production Google Tag Gateway is implemented in `cloudflare/metricsGateway.ts` and routed by `cloudflare/worker.ts` on both public hosts under `/metrics/*`.

The gateway:
- Pins all upstream traffic to `https://fps.goog`.
- Reuses `api/lib/measurementPrivacy.js` for direct-identifier and page-location sanitization.
- Accepts only GET, POST and HEAD; rejects other methods.
- Limits request bodies to 1 MB and accepts only supported measurement encodings.
- Forwards only Accept, Content-Type and User-Agent plus the required Google Tag Gateway headers.
- Never forwards cookies, authorization, referrer or caller-forwarding headers.
- Rejects upstream redirects and returns no-store responses.
- Has unit coverage in `tests/cloudflare/metricsGateway.test.ts`.

The old `api/metrics.js` Vercel function is retained as legacy code only. The production Worker no longer depends on a Vercel rewrite for measurement.

## Public Supabase client configuration

The production browser/native client uses the public Supabase URL and publishable key in `.env.production`. This publishable key is intended for client bundles; it is not a service-role key.

Never put service-role, Paystack secret, email-provider secret or other privileged credentials in `.env.production`. Keep those in protected server-side/Edge Function secret stores. Row Level Security and server-side authorization remain the data security boundary.

The build preflight reads `.env.production` and allows explicit environment overrides. The native QA build uses the same public configuration. Signed store releases remain a separate approval gate.

## Controlled production release

Production deployment is manual through `.github/workflows/cloudflare-production.yml`:
1. The reviewed source must be merged to `main`.
2. The operator starts the workflow from `main`.
3. The operator enters the exact confirmation `PROMOTE`.
4. The deploy guard rechecks `GITHUB_REF` and the confirmation before running build, artifact verification and Wrangler deployment.
5. The live post-deploy verifier checks the exact public routes and crawl surface.

The generic `npm run deploy` command is intentionally blocked. Do not bypass the guard with a direct local Wrangler deployment. A passing build is not proof of a production release.

## Crawl surface and external Cloudflare controls

The repository owns `robots.txt`, `sitemap.xml` and `llms.txt`. Cloudflare account settings can override these responses or challenge crawlers independently of repository code.

The last recorded external probe returned a Cloudflare Managed Challenge (HTTP 403 with `cf-mitigated: challenge`). The current Worker route attachment is verified through Cloudflare's control plane, but a fresh independent browser verification of the rendered public site and crawl documents is still required.

Before launch certification:
- Ensure Cloudflare does not replace the repository `robots.txt` with a managed file that omits the sitemap directive.
- Allow legitimate search/answer-engine crawlers to access public marketing pages.
- Provide a narrowly scoped verifier allowlist or complete an operator browser QA run for the challenged public routes.
- Do not disable the Managed Challenge globally just to make an automated probe green.

## Release acceptance

After promotion, verify the exact Worker version and test:
- `https://avenize.com/` and each new SEO library page.
- `https://avenize.com/sitemap.xml`, `/robots.txt` and `/llms.txt`.
- `https://app.avenize.com/app`, login, signup and recovery.
- The first-party `/metrics/*` gateway on both apex and app hosts.
- Consent denied, analytics-only, marketing-approved and consent-withdrawn network behavior.
- Auth/signup/recovery and payment/entitlement flows with approved test data.

A challenge-blocked public probe or an unverified browser journey is a release blocker, not a pass.
