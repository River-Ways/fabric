# Vercel PR Preview policy

## Purpose

Vercel is enabled only to build and inspect pull-request previews while the current production origin remains the Cloudflare Worker.

- Project: `fabric`
- Plan: Hobby
- Repository: public `River-Ways/fabric`
- Production domains: remain attached to the existing Cloudflare Worker route
- Vercel automatic GitHub aliases: disabled

## Fail-closed deployment rule

The Vercel ignored-build step returns:

- Exit code `1` (build) only when `VERCEL_ENV=preview`, the Git branch is not `main`, and `VERCEL_GIT_PULL_REQUEST_ID` is a numeric PR ID.
- Exit code `0` (skip) for production, `main`, branch pushes without an open PR, and missing or malformed metadata.

The Preview build command installs the `nspr` and `nss` runtime packages in the ephemeral Vercel build container before running the normal build, because the container does not ship all Playwright Chromium shared libraries.

This is tested in `tests/security/vercel-preview-policy.test.ts` and asserted by the ASAL-5, brand constitution, infrastructure and deployment contract gates.

## Boundaries

- No production promotion, domain assignment, DNS change, or Cloudflare Worker route change is performed by this Preview configuration.
- Preview environment variables must point to the isolated `avenize-staging` Supabase project, not production.
- Do not add production Supabase service-role credentials to Preview.
- A successful Vercel Preview is not a production release or an Ads Gate certification.
- Any future production migration from Cloudflare to Vercel requires a separate reviewed change and explicit release authorization.
