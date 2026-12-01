# Tasks: Ads Gate Closeout

**Execution rule:** discovery tasks are read-only. Implementation tasks require reviewed evidence and explicit task assignment. Production actions are excluded.

## A. Baseline and discovery

- [ ] T001 Read `AGENTS.md`, `CLAUDE.md`, canonical contracts, Cloudflare release docs, and security/privacy constitutions.
- [ ] T002 Map Ads Gate, CSP, consent, analytics, GTM, Cloudflare telemetry, signup, and onboarding code paths.
- [ ] T003 Inventory all configured and runtime-loaded tags/scripts by surface, owner, purpose, consent condition, and event contract.
- [ ] T004 Inspect effective CSP configuration and actual response headers where authorized; record differences.
- [ ] T005 Review existing Ads readiness, production telemetry, security, browser, and signup test scripts and their latest evidence.
- [ ] T006 Produce a baseline evidence matrix for FR-001 through FR-011; mark unknowns and unavailable checks honestly.

## B. Clarification and acceptance design

- [ ] T007 Confirm consent defaults, categories, persistence, withdrawal, and failure behavior with the product/privacy owner.
- [ ] T008 Confirm canonical analytics/tag ownership and approved conversion event contracts.
- [ ] T009 Define minimum CSP source requirements from observed legitimate runtime dependencies.
- [ ] T010 Define test-environment signup/onboarding fixtures and safe cleanup strategy.

## C. Scoped implementation — only after A/B review

- [ ] T011 Implement only verified CSP gaps using least-privilege directives and regression tests.
- [ ] T012 Implement only verified consent or persistence gaps and test opt-in, opt-out, and failure paths.
- [ ] T013 Implement only verified duplicate/missing event ownership or deduplication gaps.
- [ ] T014 Ensure optional telemetry/analytics failures do not block core signup or onboarding.
- [ ] T015 Add/update automated Ads Gate regression checks for confirmed requirements.

## D. Verification and certification

- [ ] T016 Run focused unit and integration tests; attach exact commands and results.
- [ ] T017 Run relevant security gates, typecheck, and production build; record failures and environment.
- [ ] T018 Run browser consent, signup, and onboarding journeys in an authorized non-production environment.
- [ ] T019 Independent QA reviews the diff and repeats acceptance checks without relying on implementer assertions.
- [ ] T020 Security review validates CSP least privilege, consent enforcement, secret handling, and relevant tenant boundaries.
- [ ] T021 Run specification/plan/tasks consistency analysis and convergence; append any remaining tasks.
- [ ] T022 Produce requirement-level closeout ledger and release recommendation.

## E. Explicitly excluded without separate approval

- [ ] T023 Production deployment, production secret changes, production migrations, release, or billing/payment operations. **Do not execute under this specification.**
