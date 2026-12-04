# Pre-Ads Public-Surface Defence

## Purpose

This control reduces accidental disclosure before public acquisition and advertising. It is a defensive release check, not an attempt to make browser-delivered code private.

Anything delivered to a browser can be inspected, copied, replayed, or reverse engineered. Keep credentials, privileged business rules, tenant data, authorization decisions, and proprietary server-side logic behind authenticated server boundaries.

## Automated enforcement

The `scripts/security/replication-surface-gate.mjs` check has three modes:

- `npm run security:public-surface:source` checks source-controlled public assets, Vite source-map configuration, and secret-related ignore rules.
- `npm run security:public-surface:artifacts` checks the production `dist/` output for prohibited credential-like paths, private-key material, provider-secret-shaped tokens, and exposed source maps.
- `npm run security:public-surface` runs both modes and therefore expects a production build to exist.

The source-only check is part of `security:all`. The artifact check is part of the production `build` chain after Vite has generated `dist/`. A missing build artifact is a failure, not a pass.

A `.map` file is always rejected. Inline source maps and remote source-map URLs are rejected. A relative `sourceMappingURL` is rejected when its target actually exists in the public build; dangling vendor references to absent map files are tolerated because they do not expose source-map content.

## Hardening requirements

1. Never place private API keys, payment secrets, signing keys, service-role credentials, or privileged tokens in frontend code or public assets.
2. Treat all frontend bundles, source files, maps, static assets, and browser network responses as public.
3. Keep production source maps disabled unless an explicitly approved private error-monitoring upload process is used and public maps remain unavailable.
4. Keep environment files and private key/certificate formats out of version control.
5. Enforce authorization and tenant boundaries on the server for every protected operation. Hiding a route or UI element is not authorization.
6. Require explicit, narrowly scoped approval for sensitive agent tools and bind approvals to the exact operation and payload.
7. Record security findings and regression tests so future changes cannot silently reintroduce a disclosure.

## What this gate does not prove

A clean static scan does not prove that the application has no secrets, that authorization is correct, that tenant isolation is effective, or that production infrastructure is configured safely. Those require dedicated secret scanning, code review, authorization and RLS attack tests, dependency and runtime checks, and production evidence.

The gate also does not certify intellectual-property protection. Client-side code cannot be made non-observable. The correct boundary is to keep sensitive logic and data server-side and enforce access controls.

## Acceptance criteria

- The source-only command exits successfully.
- A clean production build completes and the artifact-only command exits successfully.
- The normal repository security and build gates pass.
- Independent review confirms server-side authorization and tenant isolation are tested.
- No production deployment or configuration change occurs without explicit release approval.

## Failure handling

Any prohibited public artifact, private-key marker, provider-secret-shaped token, public source-map reference, missing required ignore rule, missing Vite source-map setting, or absent production artifact is a hard failure. Investigate and fix the source of the disclosure; do not suppress the finding merely to obtain a green gate.
