# Production connectivity defect — 2026-12-18

**Severity:** P0. The deployed application cannot reach its database. No one can
sign up, sign in, or use the product on `app.avenize.com`.

Discovered while investigating the pricing refresh notice. The notice was not
the question; it was the symptom.

## Evidence

1. **The browser makes no database requests.** Loading `https://app.avenize.com/signup`
   and attempting a signup produced **zero** requests to any `*.supabase.co`
   host.
2. **The application says so itself.** Console:
   `[Avenize] Missing VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY. The app will not connect.`
3. **The deployed chunk is a placeholder build.**
   `/assets/supabase-iBja0FpV.js` (4,277 bytes) contains
   `placeholder.supabase.co` and **no** project URL. Its content hash is
   identical to a local build produced without environment variables, which is
   what a build with no configuration produces.
4. **Pricing shows the designed fallback**, "We couldn't refresh current
   pricing. The last published prices are shown." — and it does show prices
   (₦12,500 / ₦40,000 / ₦93,333 …), so the fallback works. The fallback is not
   the defect; the missing configuration is.

## What still works

- Marketing pages render (they are static).
- Pricing renders from `FALLBACK` tiers.
- The Supabase project itself is healthy: `get_pricing_tiers()` exists live,
  is granted to `anon`, and returns five tiers as JSONB. Verified directly
  against the database.

## What cannot work

- Signup, sign-in, onboarding, and every data-backed screen.
- The authenticated workspace cannot be visually verified at all, because
  there is no working authentication to reach it.

## Root cause

The deployed artifact was built without `VITE_SUPABASE_URL` and
`VITE_SUPABASE_ANON_KEY`. The GitHub workflow
(`.github/workflows/cloudflare-production.yml`) passes both from secrets, so
either that path did not produce this artifact, or the secrets are empty in the
environment that did (Cloudflare Workers Builds has its own build variables).

## Repo-side guard added

`scripts/verify-deploy-env.mjs` previously warned unless `REQUIRE_DEPLOY_ENV=1`
was set, and nothing set it — so a dead bundle could be built and shipped. It
now treats a deploy context as requiring configuration:

```
CF_PAGES | WORKERS_CI | CF_PAGES_BRANCH | VERCEL  →  fail closed
local build                                          →  warn, exit 0
```

It is also the first step of `npm run build`, so Cloudflare's own build command
runs it. Negative-tested: `CF_PAGES=1 node scripts/verify-deploy-env.mjs`
exits 1; a local run exits 0 with warnings.

## Owner action (no production change made here)

Full runbook: **`CLOUDFLARE_PRODUCTION_BUILD_CONFIGURATION_2026-12-18.md`**.

1. Cloudflare → Workers & Pages → `avenize` → Settings → Build → Variables:
   `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY` (publishable, never
   service-role) and `REQUIRE_DEPLOY_ENV=1`. Build command stays `npm run build`.
2. Rebuild and redeploy.
3. Prove it with the deployed assets, not with the dashboard:

```bash
curl -s https://app.avenize.com/ | grep -oE '/assets/index-[A-Za-z0-9_-]+\.js'
# fetch that bundle, then its supabase-*.js chunk:
#   the chunk must contain your project URL and must NOT contain placeholder.supabase.co
```

4. Then the authenticated workspace can be verified with
   `node scripts/verify-brand-isolation.mjs`.

## Governance

No production configuration, secret, DNS record or deployment was changed.
This document records a defect and the guard that prevents it recurring.
