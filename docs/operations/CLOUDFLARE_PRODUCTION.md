# Avenize Cloudflare Production

## Target

- `avenize.com` — public marketing site
- `app.avenize.com` — authenticated application
- `assets.avenize.com` — Cloudflare R2 asset/OCR origin
- Supabase — database, auth, edge functions and data services
- Vercel — not a production serving dependency

## Worker

`wrangler.jsonc` deploys the static Vite build from `dist` through the authoritative `cloudflare/worker.ts` entrypoint.
The Worker provides SPA fallback, host-aware canonical redirects, app noindex/cache policy, and baseline security headers.

The deployed Worker name is `avenize`. Keep this name aligned with `wrangler.jsonc`, the promotion workflow and production verification scripts.

## Required Cloudflare configuration

1. The `avenize.com` zone must be active in Cloudflare.
2. Deploy the `avenize` Worker using the controlled production promotion workflow and the `CLOUDFLARE_API_TOKEN` and `CLOUDFLARE_ACCOUNT_ID` secrets in the production environment.
3. Route the apex and `app` host to the Worker through Cloudflare Custom Domains. Keep the marketing and application hostnames distinct at the application layer.
4. Keep `assets.avenize.com` mapped to the R2 bucket that contains the Tesseract assets under `/tesseract/`.
5. Verify HTTPS, DNS, CORS and the browser GET/worker fetch contract before the first production promotion.

## Release process

Production deployment is deliberately manual through `.github/workflows/cloudflare-production.yml`.
The operator must run it from `main` and type `PROMOTE` to start a deployment. This prevents ordinary branch activity from becoming production traffic.

Cloudflare Workers Builds is **not** the current production trigger. Do not enable automatic Git-based production deploys unless the release-control policy is intentionally changed.

## Smoke checks after cutover

- `https://avenize.com/` returns the marketing page.
- `https://app.avenize.com/` redirects to `/app` and is `noindex`.
- Marketing `/signup`, `/login`, `/onboarding` and other application paths canonicalize to the app host; the browser-level `/signup` interaction can still open the pre-signup flow before the app transition.
- Pricing/CTA events remain gated by the configured Meta Pixel ID.
- `https://assets.avenize.com/tesseract/worker.min.js` and the WASM/language assets return successfully with browser-safe CORS.
- No production route depends on Vercel.

## Crawl surface

`public/robots.txt`, `public/sitemap.xml` and `public/llms.txt` build into
`dist/` and are served as static assets. Two things can override them without
any code error:

1. A Cloudflare-managed `robots.txt` (the Content Signals feature) replaces the
   repository file entirely. Observed live: the served file had none of the
   repository directives, no `Disallow: /app`, and no `Sitemap:` line.
2. A Cloudflare Managed Challenge returns an HTML challenge for public
   documents. `robots.txt` is exempt from the challenge; `sitemap.xml` and
   `llms.txt` are not.

Both are Cloudflare-side settings and cannot be corrected from the repository.
`scripts/verify-cloudflare-production.mjs` asserts the repository crawl surface
and, live, asserts that `/sitemap.xml` returns 200 and that the served
`robots.txt` is the repository file. A regression is a failing check rather
than a silent loss of crawlability.

Required Cloudflare-side actions before launch certification:

- Stop overriding `robots.txt` for the `avenize.com` zone, or reproduce the
  repository file including the `Sitemap:` directive.
- Exempt `/sitemap.xml`, `/llms.txt` and `/robots.txt` from the Managed
  Challenge, or place a verifier allowlist in front of them.
- Let search and answer engine crawlers reach the public marketing pages. A
  challenge on the marketing HTML blocks indexing and AI answer engines.

## Current cutover state

Public DNS for `avenize.com`, `app.avenize.com` and `assets.avenize.com` is already proxied through Cloudflare. The source configuration and release workflow are ready, but the Worker attachment, R2 object delivery and live HTTPS smoke checks are not considered complete until the authenticated Cloudflare production connection is used for a controlled promotion.

As observed on 2026-10-08, every live probe of all three hosts returns
`HTTP 403` with `cf-mitigated: challenge`. Production is therefore shielded
rather than served: the Worker cannot be observed, and the crawl surface above
is degraded. This is an external (Cloudflare account) blocker, not a repository
defect — the verifier separates the two and exits `2` for the external case.

## Mandatory GitHub release enforcement

The repository's active `Protect main` ruleset currently requires one approving
review but has no required status checks. The repository code cannot change that
account-level setting. Before treating the pipeline as enforced, edit
**Settings → Rules → Rulesets → Protect main** and add this single required
status check:

- `Avenize Release Evidence` (GitHub Actions)

That check waits for the exact PR head SHA and fails closed unless all of these
workflows complete successfully:

- CI (typecheck, lint, unit tests, database migration/RLS tests, UX and build)
- Schema Drift Check
- Avenize Cloudflare PR Preview
- Avenize Operationalization
- Avenize Launch Security
- ASAL-5 Security Gate
- Avenize Brand Constitution
- UX Tests
- Dependency Review
- Avenize Chain Verification
- Capability Foundation Gate

Do not mark this check optional and do not add a bypass actor. Keep the existing
one-approval requirement. If the required check is not selectable yet, push a
PR so GitHub registers its first run, then return to the ruleset and select it.

The production workflow independently re-checks that the deployed main commit
is the merge commit of a merged PR and that the same PR head has successful
release evidence. It then performs typecheck, unit tests, localization,
deployment-environment validation, Cloudflare build verification and live
post-deploy probes. It remains manual and requires the protected `production`
environment plus the operator's `PROMOTE` confirmation.

Mobile store builds, acquisition/ads evidence and real-customer acceptance are
separate launch certifications, not a reason to weaken security or silently
mark a web deployment as fully launch-certified. They must remain explicitly
blocked from the capabilities they govern until their own evidence passes.
