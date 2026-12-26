# Avenize Vercel Production

## Platform target

Vercel is the intended primary web deployment platform for the Vite application.
The existing Vercel project is `fabric`, connected to `River-Ways/fabric`,
with production branch `main`. Cloudflare remains a controlled fallback during
migration and is not to be promoted or removed as part of this change.

## Build contract

- Framework: Vite
- Install: `npm ci`
- Build: `npm run build` (the build runs `verify:deploy-env` first; Vercel's `VERCEL=1` environment makes missing or malformed Supabase browser configuration a hard failure)
- Output: `dist`
- Supabase browser configuration is inlined by Vite at build time. The Vercel
  Production and Preview environments must each contain
  `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`.
- Meta Pixel is enabled only by `VITE_META_PIXEL_ID`; it is public configuration,
  not a server secret. The browser implementation additionally requires
  `cookie_consent.marketing === true`.

Never print or commit environment values. The Supabase anon/publishable key is
intended for browser use and is not a service-role key. Service-role, payment,
email-provider and other privileged secrets must remain in Supabase Edge
Function secrets or protected server-only environments.

## Routing and host contract

- `avenize.com`: public marketing pages.
- `app.avenize.com`: application SPA, including authenticated routes.
- `www.avenize.com` and the retired `avenize.riverwayse.com` host redirect to
  the apex marketing host.
- Marketing-host login/signup/app routes redirect to the app host.
- The app host root redirects to `/app`.
- Public marketing SPA routes are explicitly rewritten to the Vite shell;
  static marketing pages and static assets are served as files.
- Unknown marketing paths must remain real 404s, not be rewritten to the SPA
  shell. Verify this against the deployed preview; Vercel routing precedence
  and static output must be tested rather than assumed.

## Browser security and caching

`vercel.json` owns the Vercel response headers. The policy includes HSTS,
nosniff, frame denial, referrer and permissions policies, a restrictive CSP,
and the consent-gated Meta Pixel script origin. Content-hashed `/assets/*`
files are immutable; `/sw.js` must revalidate and retain root scope. App and
authentication routes are noindex and no-store.

The CSP must be validated in a real browser. In particular,
`src/lib/metaPixel.ts` loads `https://connect.facebook.net/en_US/fbevents.js`.
Without that script origin, the pixel cannot load even when the ID and consent
are present. Denied and withdrawn consent must produce no Meta requests.

## First-party measurement gateway

The consent-approved Google tag is served through the first-party `/metrics/`
path. Vercel rewrites that path to the `api/metrics.js` function, which proxies
only to the fixed `https://fps.goog` origin.

The function must preserve the gateway's privacy contract:

- Allow only GET, POST and HEAD.
- Validate the internal rewritten path and fixed upstream origin.
- Strip direct-identity query parameters and sanitize page-location values.
- Sanitize form, text and JSON measurement bodies; reject unknown encodings.
- Forward only Accept, Content-Type and User-Agent plus the required Google
  Tag Gateway headers.
- Never forward cookies, authorization, referrer, caller IP or forwarding
  headers.
- Reject upstream redirects and return no-store responses.

The Vercel deployment contract and unit tests enforce this route and sanitizer.
A successful static build is not proof of live Google measurement; Preview
network tests must still prove analytics-consent gating and withdrawal.

## External project settings that code cannot change

Before enabling customer traffic, an operator must verify in the Vercel project:

1. Project is `fabric` and linked to `River-Ways/fabric`.
2. Production branch is `main`.
3. Public deployments are not blocked by Vercel Authentication / SSO. Preview
   protection may remain enabled, provided the authorized E2E runner can access
   the preview safely.
4. Required environment variable names exist in Production and Preview scopes.
   Verify presence without printing values.
5. `avenize.com` and `app.avenize.com` are assigned to the intended project,
   with correct verification and TLS status.
6. Vercel's build is from the exact reviewed commit SHA.

Do not disable SSO/protection or alter domains merely to make a test pass.
Resolve the correct access policy with an owner-approved configuration.

## Release and acceptance sequence

1. A reviewed branch/PR passes `npm ci`, `npm run build`,
   `npm run verify:vercel-config`, unit tests and the repository's blocking CI.
2. Vercel creates a Preview for the exact PR SHA.
3. Verify the preview's served bundle contains the real Supabase project URL
   and publishable key fingerprint, without printing either value.
4. Verify marketing pages, 404 behaviour, app SPA routes, redirects, canonical
   URLs, headers, CSP, service worker, OCR asset loading, and mobile layouts.
5. Run browser auth/signup/recovery and Ads Gate consent cases against Preview.
6. Verify payment and entitlement journeys with provider sandbox/test data and
   persisted test records; no production payment writes.
7. Independently rerun acceptance checks against the same exact SHA.
8. Only after certification may the owner authorize production deployment or
   DNS/domain cutover. This repository change does not perform either action.

## Known non-code dependencies

- Vercel project environment variables are configured outside this repository.
- SSO/deployment protection and custom-domain assignment are Vercel project
  settings, not source-code settings.
- Supabase Auth Site URL and redirect allowlist must include the production
  domains and the exact preview callback origins required for testing.
- R2 OCR assets currently have a Cloudflare dependency. The Vercel preview must
  prove the existing asset origin remains reachable with correct CORS; migrating
  the bucket is not part of this change.
- Supabase Edge Functions and scheduled jobs remain on their existing Supabase
  runtime unless separately migrated and certified.

## Current status

This document and `vercel.json` define the repository-side migration candidate.
They do not prove the Vercel project settings, build, preview, customer access,
auth, payments, or production cutover. A READY deployment on an older SHA is not
evidence for the current candidate.
