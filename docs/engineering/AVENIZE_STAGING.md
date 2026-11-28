# Avenize staging environment

## Purpose

Staging is the integrated product-validation environment for Avenize. It is not a production alias and must not share production credentials, database state, storage buckets, or payment credentials.

## Dedicated resources

- Cloudflare Worker: `fabric-staging`
- Worker config: `wrangler.staging.jsonc`
- Public host: workers.dev only; no custom production routes
- Supabase project: `avenize-staging`
- Supabase project ref: `dirvyyngmsmphtgvkjoh`
- Supabase URL: `https://dirvyyngmsmphtgvkjoh.supabase.co`

The staging Worker is intentionally not attached to `avenize.com` or `app.avenize.com`.

## Required GitHub environment secrets

Create the GitHub Environment `avenize-staging`, require an independent reviewer for deployment approval, and add these uniquely named secrets. Do not reuse production secrets or paste values into source files.

- `AVENIZE_STAGING_SUPABASE_URL` — must equal the staging URL above
- `AVENIZE_STAGING_SUPABASE_ANON_KEY` — staging publishable/anon key only
- `AVENIZE_STAGING_SCHEMA_CERTIFIED_SHA` — exact source SHA that passed staging schema/RLS certification
- `AVENIZE_STAGING_CLOUDFLARE_API_TOKEN` — scoped to the staging Worker deployment
- `AVENIZE_STAGING_CLOUDFLARE_ACCOUNT_ID` — Cloudflare account ID

The workflow refuses to proceed unless the URL is the exact staging project and the schema-certification secret equals the current source SHA. Configure environment protection so an independent reviewer approves the job. It never reads production Supabase secret names.

## Deployment sequence

1. Run the build-only PR workflow. PR code receives placeholder Supabase values and no Cloudflare credentials.
2. Dispatch `Avenize isolated staging deploy` from the dedicated implementation branch and type `DEPLOY-STAGING`.
3. The workflow requires the existing `Schema Drift Check` workflow to have completed successfully on the exact source SHA. That workflow runs the repository's fresh-PostgreSQL migration replay and RLS/tenant attack suite.
4. It checks frontend references against the repository migration set and runs the staging API probes in `READ_ONLY=1` mode. This mode skips every potentially mutating RPC.
5. It requires `AVENIZE_STAGING_SCHEMA_CERTIFIED_SHA` to equal the exact source SHA. Set this secret only after the staging schema inventory and independent review have passed; configure the GitHub environment to require a reviewer other than the code author.
5. Only after these gates pass does the workflow build against staging, verify the artifact, and deploy `fabric-staging`.

## Runtime acceleration work

- The dependency-free Rust shared-core/mobile bridge from draft PR #727 has been ported into this current-main implementation branch and is covered by a dedicated Rust CI job. The original PR #727 remains a separate draft on its older workspace base; do not merge both implementations. Native mobile bindings and WASM integration remain unverified.
- A dependency-free Erlang/OTP session-coordination service now lives in `runtime/beam`. Its container build runs compilation and EUnit; it is not yet deployed or connected to business-data authorization.
- The BEAM service is intended for transient process supervision and realtime session coordination only. PostgreSQL remains authoritative for durable business state.
- Cloudflare Containers is the candidate managed BEAM host, but Cloudflare documents it as a Workers Paid plan feature. Do not upgrade or change billing to enable it. Confirm existing entitlement first; otherwise keep the service isolated until an approved free host is available.

## Current readiness blocker

The repository currently contains 469 SQL migration files using sequential and legacy suffix names; these are not a standard 14-digit Supabase migration set. The connected staging project reports one Supabase migration-history entry and nine public tables. Those counts are not directly comparable. The staging schema is not certified: the existing exact-SHA `Schema Drift Check` migration replay and RLS suite must pass, followed by read-only staging API probes and independent schema review. The latest GitHub Actions jobs are failing before steps start, so there is no passing evidence yet. The exact-SHA certification secret is deliberately unset.

Do not bypass this gate by manually inserting migration-history rows, replaying the full chain against a non-empty database, or pointing the app at production.

## Required certification after deployment

- Confirm the deployed Worker SHA and workers.dev URL.
- Verify login, onboarding, invitations, tenant isolation, RLS, finance and payroll boundaries, and core module CRUD with synthetic test data.
- Verify offline/local-first behaviour and conflict handling without caching sensitive data indiscriminately.
- Run keyboard, screen-reader, reduced-motion, mobile-width, and performance checks.
- Keep payments in provider test mode; do not submit live transactions.
- Record test evidence against the exact deployed SHA.

Staging must never auto-promote to production. Production release requires its own explicit approval and independent certification.


## Cloudflare branch preview and browser baseline

The branch preview is configured separately from production:

- Preview name: `avenize-staging`
- Wrangler file: `wrangler.staging.jsonc` (Worker name `fabric-staging`, no production routes)
- Build command: `bash scripts/verify-staging-build.sh` (Cloudflare Workers Builds auto-build enabled for this branch)
- Deploy/measurement command: `bash scripts/deploy-and-measure-staging-preview.sh`
- Preview build variables are deliberately fake (`https://example.supabase.co`, `ci-test-key`). The preview is a UI/performance preview only; it is not connected to any customer or staging database.
- The deploy script creates/updates a Cloudflare Worker Preview, then runs unauthenticated GET-only Playwright navigation samples for desktop and emulated mobile. It records per-route p50/p95 TTFB, FCP, LCP and navigation timings. These measurements are one Cloudflare build environment, not global performance claims.
- Cloudflare Worker Preview URLs are public by default. Do not enter real customer data. Keep the placeholder backend until a separately certified staging database is ready.

## Observed staging database state (read-only inspection)

The dedicated Supabase staging project currently has nine public tables. All nine report zero rows; `auth.users` has zero rows and `storage.objects` has zero rows. RLS is enabled on all nine tables, but `pg_policies` returns zero public-table policies. There are ten public `SECURITY DEFINER` functions; seven are executable by `anon` and eight by `authenticated`. Function bodies require per-function review before classifying those grants as exploitable, but this is not a certified app schema.

No reset or migration was performed. The staging database remains unchanged. A clean rebuild still requires explicit approval to reset this empty-but-incomplete staging schema, followed by the full repository migration replay, RLS/tenant suite and independent review.

## Current build execution status

GitHub Actions jobs still fail before steps start because hosted runners are not allocated (`runner_id=0`). The connected Cloudflare Workers Build service is being used as the alternate runner. Its exact-SHA run is not yet complete; do not report any frontend, Rust, database, Erlang or browser-performance checks as passing until the Cloudflare build logs confirm them.
