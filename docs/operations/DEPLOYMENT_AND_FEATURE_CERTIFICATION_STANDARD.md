# Avenize deployment and feature-certification standard

**Effective date:** 2026-12-09  
**Repository:** `River-Ways/fabric`  
**Production runtime:** Cloudflare Workers  
**CI target:** CircleCI (migration in progress)  
**Active production promotion:** GitHub Actions (manual, until CircleCI release parity is verified)  
**Production Worker identity:** `fabric` (preserve the currently routed Worker)

## Binding architecture decision

The live Cloudflare zone currently routes both `avenize.com/*` and `app.avenize.com/*` to Worker `fabric`. The separate Worker `avenize` has a later upload/deployment record but is not the Worker named by those routes. Therefore:

- Keep the live `fabric` Worker and routes unchanged.
- Align repository Wrangler configuration and all static release assertions with `fabric`.
- Do not rename, retarget, delete, or deploy either production Worker as part of this branch.
- CircleCI is the target for CI validation. The migration is not complete until the required build, test, security, schema, preview and certification checks have equivalent successful CircleCI evidence.
- Until CircleCI production-release parity is independently verified and approved, GitHub Actions remains the active and sole production-promotion mechanism. Cloudflare remains the runtime; do not create competing production deploy paths.
- Production promotion remains manual, from `main`, with the explicit `PROMOTE` confirmation and protected `production` environment in the currently active GitHub Actions workflow. CircleCI must not promote production during the migration.
- Vercel Git deployments remain disabled.
- PR previews must use isolated, PR-scoped Workers and must never modify production routes.

## Release lifecycle

1. **Change:** commit to a short-lived branch; every change links to an issue/PR and affected feature IDs.
2. **Validate:** parallel CI for formatting/lint, typecheck, unit/integration tests, security, schema drift, design/brand constitution, accessibility, performance, mobile and feature completeness.
3. **Preview:** deploy the exact PR SHA to an isolated Cloudflare preview Worker; record URL, Worker name, SHA, build artifact and expiry/cleanup result.
4. **Certify:** run browser-level acceptance journeys against the preview, including authorization boundaries, tenant isolation, failure/retry paths and telemetry. No synthetic data may be represented as real customer proof.
5. **Approve:** require all applicable checks and human review; production environment approval is mandatory.
6. **Promote:** manually promote only the exact approved SHA from `main`; capture Cloudflare deployment/version IDs.
7. **Verify:** probe the live host and verify served build identity, core journeys, security headers, data persistence and error rates.
8. **Recover:** if post-deploy verification fails, stop rollout and use the documented Cloudflare version rollback procedure; record the incident and re-certify.

A green build is not a deployment. A deployment record is not proof of a working feature. A feature is certified only when its required user journey is independently verified on the target environment.

## Feature certification states

Use only these states in the register:

- `NOT_STARTED` — no implementation evidence.
- `IMPLEMENTED_UNVERIFIED` — code exists; required tests or live evidence are incomplete.
- `TESTED` — automated and/or controlled test evidence passes at a named SHA.
- `PREVIEW_VERIFIED` — end-to-end journey independently passes on an isolated preview.
- `DEPLOYED_UNVERIFIED` — exact SHA is deployed, but live journey verification is incomplete.
- `PRODUCTION_VERIFIED` — live journey and operational checks pass at the deployed SHA.
- `BLOCKED` — external dependency or control prevents verification; state owner and unblock condition.
- `REGRESSION` — previously certified journey no longer passes.

Every register entry must include feature/journey, owner, evidence URL or artifact, tested SHA, environment, last verified timestamp, dependencies, known limitations and next action. Never infer status from PR title, code presence, workflow existence or a passing unrelated check.

## Required release evidence

- Exact commit SHA and immutable build/artifact identity.
- CI workflow run URL and individual required check conclusions (CircleCI once migrated; current production-promotion evidence remains in GitHub Actions until parity is approved).
- Cloudflare preview/deployment/version ID and route/hostname mapping.
- Browser test report, screenshots/video where useful, accessibility results and console/network errors.
- Security evidence: authentication, authorization, tenant isolation, input validation, abuse controls, secrets scan and dependency review.
- Backend evidence: migration/schema compatibility, Edge Function authorization, RLS and data persistence. Production migrations require separate approval.
- Customer journey evidence: registration, verification, login/recovery, workspace creation, invitation acceptance, first useful business action, transactional email, billing and support.
- Operational evidence: health, logs, alerting, rollback readiness and post-deploy smoke checks.

## Non-negotiable safety boundaries

No production deploy, production route/DNS/Worker change, production secret/config mutation, database migration, merge, payment, or paid infrastructure change without explicit owner approval. Read-only inspection and branch/PR changes are allowed. Do not print or expose secret values; report only presence/absence and validation outcomes.

## Work execution standard

Use the existing seven workforce roles; do not create additional agents. Follow **FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY → CLOSE**. The integration lead maintains the evidence ledger and resolves overlapping PRs before parallel implementation. Report completed work separately from queued, blocked, unverified and not-started work.
