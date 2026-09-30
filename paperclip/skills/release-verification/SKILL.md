---
name: release-verification
description: Verify Avenize builds, tests, deploys, and behaves correctly in production.
---

# Release Verification

Use the project's existing verification gates where relevant:

- npm run typecheck
- npm run lint
- npm run test:unit
- npm run test:e2e
- npm run test:ux
- npm run test:ui-contract
- npm run avenize:governance:check
- npm run avenize:ads-readiness
- npm run test:production:auth
- npm run test:production:payment
- npm run verify:cloudflare-live

Do not run every gate blindly; select gates based on changed surfaces, then run the full release gate before final release.
