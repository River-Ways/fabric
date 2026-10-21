# Customer-Safe Feature Delivery

## Purpose

Avenize must continue to improve without disrupting customers' live work. New functionality is delivered behind a controlled, reversible path; unfinished or unverified work must not appear in the customer experience.

This policy applies to the Business OS, organization administration, platform administration, billing, advertising integrations, and the post-ads Marketplace.

## Release invariants

1. **Production stays usable.** Existing critical journeys must keep working: authentication, organization selection and membership, role/permission enforcement, projects, finance, HR, subscriptions and billing, and customer data access.
2. **Unfinished work stays hidden.** A feature is not customer-visible until its intended audience, permissions, failure states, support path, and rollout method are verified.
3. **Feature flags are not authorization.** A flag controls presentation/availability only. Server-side authorization and database RLS remain authoritative. A hidden button is never a security boundary.
4. **Changes are reversible.** Every user-facing release identifies a disablement or rollback procedure. Database changes must not require an unsafe rollback to restore service.
5. **No silent data loss.** Data migrations and backfills are staged, observable, and reconciled before old paths are removed.
6. **No release by green-build assumption.** CI results, critical-journey tests, and live post-release checks are distinct evidence and must be recorded separately.

## Required development-to-release path

### 1. Isolate

- Work on a dedicated branch and a focused pull request.
- Keep the change small enough to review and test.
- Do not mix unrelated product features, schema changes, and release-infrastructure fixes.
- Never commit credentials, production data, or local audit artifacts.

### 2. Define the customer boundary

For each feature, record:
- target roles and organizations;
- required permissions and server-side enforcement;
- data read/written and tenant-isolation expectations;
- existing journeys that could be affected;
- expected behavior when a dependency fails;
- whether the feature is internal-only, staged, or generally available.

### 3. Gate exposure

- Reuse the existing `src/lib/useFeatureFlag.ts`, `feature_flags` table, and `resolve_feature_flag` resolver where suitable. Do not introduce a second feature-flag system.
- Existing hook behavior defaults to disabled when there is no authenticated staff context or resolution fails. Preserve that fail-closed behavior for new functionality.
- Before relying on flags for a rollout, verify the flag's database policy, resolver behavior, audience/tenant scope, and authorized administration path. A client-side flag is not an authorization boundary.
- Default unfinished or unconfigured features to off.
- Restrict internal previews to explicitly authorized testers.
- For staged rollout, increase exposure only after the previous stage passes its checks.
- Provide a tested kill switch for independently disableable features.
- If a flag cannot be evaluated safely, fail closed for the new feature while preserving existing core journeys.

### 4. Verify before release

- Run formatting, type checking, lint, build, and focused tests.
- Run regression tests for affected existing journeys and authorization boundaries.
- Test loading, empty, error, retry, and permission-denied states.
- For schema or data changes, verify backward compatibility and document backup, reconciliation, and recovery requirements.
- Distinguish infrastructure failures where no runner/job steps executed from actual test failures; do not treat either as a pass.
- Keep the PR unmerged when required checks have not actually executed successfully.

### 5. Roll out and observe

- Release to internal testers first when feasible.
- Use a small, reversible cohort before general availability when supported by the product architecture.
- Check application errors, authentication and authorization failures, key journey completion, and customer support signals after each stage.
- Stop rollout and disable or roll back the feature when critical regressions appear.
- Record the release SHA, checks, rollout scope, owner, and recovery decision.

## Database and deployment safety

- Prefer expand-and-contract changes: add compatible structures, deploy compatible application code, migrate and reconcile data, then remove obsolete structures in a later release.
- Avoid destructive migrations, broad production writes, and irreversible changes without verified backup/recovery and explicit authorization.
- Cloudflare is Avenize's production hosting path; do not use the legacy Vercel path as a substitute.
- A successful preview or CI run does not prove production is healthy. Verify the actual Cloudflare deployment and key live journeys after an approved release.
- During a release freeze, do not deploy, run production migrations, change billing, or merge gated changes without explicit approval.

## Minimum release record

Every customer-facing release should record:

- [ ] Change purpose and customer impact
- [ ] Target roles, tenant boundary, and server-side authorization
- [ ] Feature-flag default and intended rollout scope, if applicable
- [ ] Focused tests and regression checks with actual results
- [ ] Database compatibility, backup, and reconciliation evidence when applicable
- [ ] Disablement/rollback procedure and responsible owner
- [ ] Deployment SHA and production verification evidence
- [ ] Decision: proceed, hold, or roll back

## Product sequencing

The Marketplace for resources and services remains in the **post-ads plan**. It must not become a pre-ads release blocker or be exposed to customers early. Current work should preserve compatibility without expanding the current launch scope.

## Non-negotiable outcome

Customers should experience reliable improvements, not our internal development process. When verification or recovery is unavailable, hold the release rather than expose customers to an unverified change.
