# Avenize free development control stack

This repository now contains the free/open-source controls that can run around the existing GitHub + Cloudflare + Supabase stack.

## Active in source

- Playwright: existing unit/UX/E2E coverage plus a dedicated production smoke configuration.
- Sentry: existing lazy, DSN-gated runtime error reporting.
- PostHog-compatible analytics: zero SDK dependency; disabled unless `VITE_POSTHOG_KEY` is configured.
- k6: read-only production performance smoke.
- Bruno: version-controlled HTTP smoke collection.
- GitHub Actions: scheduled/manual production certification without deploying production.

## Production certification

`npm run test:e2e:production`

Default target:

`https://app.avenize.com`

Override with:

`PLAYWRIGHT_BASE_URL=https://some-preview.example npm run test:e2e:production`

The certification workflow is:

`.github/workflows/production-certification.yml`

It runs every six hours and can also be started manually. It does not deploy anything.

## Analytics

Set these public Vite variables in the production build environment when PostHog is desired:

- `VITE_POSTHOG_KEY`
- optional `VITE_POSTHOG_HOST` (defaults to `https://us.i.posthog.com`)

No secret is required for the browser event transport. The implementation deliberately fails closed: if the key is absent or analytics is unavailable, the product continues normally.

Initial events include:

- `app_loaded`
- `page_view`
- `signup_completed`
- `business_created`

The event helper also defines the commercial/product funnel vocabulary so feature flows can adopt it consistently.

## k6

Local example:

`k6 run k6/avenize-smoke.js`

Environment variables:

- `BASE_URL`
- `VUS`
- `DURATION`

The smoke test only performs GET requests against public routes.

## Bruno

Open `bruno/avenize` as a Bruno collection. The collection currently covers root and onboarding health checks and uses `https://app.avenize.com` as its default environment.

## Cloudflare Queues

Queue processing should be added only after the production Cloudflare account has the required queue resources. The current deployment configuration is intentionally not changed to reference a non-existent queue, so this work cannot break the existing Cloudflare deployment.

Recommended first queue consumers are payment/webhook processing and long-running meeting/automation jobs.

## Release rule

This stack separates:

1. source correctness,
2. build correctness,
3. browser correctness,
4. live production reachability,
5. production performance,
6. runtime error visibility,
7. product funnel visibility.

A passing source build is therefore not treated as proof that production works.
