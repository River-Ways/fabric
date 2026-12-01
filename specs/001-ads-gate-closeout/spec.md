# Feature Specification: Ads Gate Closeout

**Feature Branch**: `001-ads-gate-closeout`
**Status**: Discovery specification — repository baseline and live behavior not yet independently verified
**Priority**: Release-critical

## Problem statement

Avenize needs a trustworthy, production-safe advertising and measurement journey. The current Ads Gate must be assessed against the actual code, deployed Cloudflare configuration, consent behavior, analytics ownership, and real-user flows. Existing scripts or tags must not be assumed correct merely because they are present.

The goal is to identify and resolve verified release blockers, then produce an evidence-backed release decision without weakening security or changing production state without approval.

## User stories

### US1 — A visitor can use Avenize without unwanted tracking
As a visitor, I need tracking and advertising measurement to respect the applicable consent and privacy choices so that my choices are honored consistently.

**Acceptance scenarios**
- Given a visitor has not granted optional consent, when a page loads, then optional tracking does not execute contrary to the approved consent policy.
- Given a visitor changes their consent choice, when the choice is saved, then subsequent behavior reflects that choice and does not silently revert.
- Given a consent or measurement dependency fails, when the page loads, then core product and signup functionality remain usable.

### US2 — Measurement is accurate and non-duplicated
As the Avenize operator, I need one clearly owned measurement path for each approved event so that conversion reporting is not duplicated or misleading.

**Acceptance scenarios**
- Given an approved signup/conversion journey, when it completes, then each approved event is emitted according to its documented ownership and deduplication contract.
- Given duplicate or conflicting tags are detected, when the inventory is reviewed, then removal is proposed only after ownership, dependencies, and impact are verified.
- Given measurement is blocked by browser policy or network failure, when the user completes signup, then signup remains functional and the failure is observable without fabricating a conversion.

### US3 — The production journey is secure and reliable
As a real customer, I need the public site, signup, and onboarding journey to work under the actual production security policy.

**Acceptance scenarios**
- Given the production Content Security Policy, when required first-party and explicitly approved third-party resources load, then only the minimum necessary origins and directives are allowed.
- Given an unapproved script or origin is introduced, when security checks run, then the change is rejected or flagged.
- Given a new user signs up, when the supported onboarding journey completes, then real persisted state is used and tenant boundaries remain enforced.

### US4 — Release readiness is evidence-based
As the release owner, I need a clear account of verified behavior, outstanding risks, and unavailable checks before authorizing release.

**Acceptance scenarios**
- Given all required local and CI checks pass, when the closeout report is produced, then it distinguishes those results from live production verification.
- Given any critical requirement is unverified, blocked, or failing, when the release decision is produced, then the gate does not report a clean pass.
- Given production verification or deployment is requested, when approval is absent, then no production action is performed.

## Functional requirements

- **FR-001**: Inventory all active and configured analytics, tag-manager, advertising, consent, and telemetry integrations on relevant Avenize surfaces.
- **FR-002**: Identify the authoritative owner, purpose, trigger, consent dependency, and event contract for each integration.
- **FR-003**: Inspect effective CSP headers and directives on the actual Cloudflare production path; compare them with repository configuration and required runtime resources.
- **FR-004**: Verify whether Cloudflare telemetry/beacon behavior is intentionally enabled, blocked, or redundant; do not weaken CSP without evidence and approval.
- **FR-005**: Verify consent state transitions, persistence, default behavior, and behavior when consent services fail.
- **FR-006**: Verify signup and onboarding using real application flows and persisted records in an authorized non-production test environment.
- **FR-007**: Verify event uniqueness, deduplication, and failure handling for approved conversion events.
- **FR-008**: Preserve core page, authentication, signup, and onboarding availability when optional analytics or advertising dependencies fail.
- **FR-009**: Add or update automated checks that detect policy regressions, duplicate ownership, and broken user journeys.
- **FR-010**: Produce a closeout ledger linking every requirement to code locations, tests, execution results, and any live evidence.
- **FR-011**: Keep production secrets, production data writes, migrations, deployment, and release actions outside scope unless separately authorized.

## Scope

- Repository and configuration audit of the Ads Gate path.
- CSP, consent, telemetry, analytics/tag ownership, and conversion event behavior.
- Signup/onboarding reliability and relevant automated tests.
- Evidence ledger and release recommendation.

## Non-goals

- Replacing the analytics platform or advertising provider without a separately approved decision.
- Removing GTM, analytics IDs, Cloudflare telemetry, or tags solely because they appear duplicated.
- Introducing new tracking, advertising SDKs, or third-party origins without a documented need and privacy/security review.
- Deploying, changing production secrets, running production migrations, or releasing.
- Rebuilding unrelated Avenize modules or doing broad visual redesign.

## Constraints and assumptions

- Cloudflare Workers is the authoritative production serving path.
- Supabase authorization and RLS remain authoritative for tenant-scoped data.
- Existing repository contracts and security policies take precedence over generated suggestions.
- The exact current production CSP, tag ownership, consent behavior, and remaining Ads Gate blockers are discovery items; this specification does not assert that any one issue is currently present.
- Test credentials and production access are not assumed to be available.

## Definition of done

Every functional requirement has a mapped implementation or an explicitly documented existing implementation, an acceptance test or justified verification method, and recorded evidence. Critical security/privacy requirements must pass independent review. Any unavailable live check remains explicitly unverified. No production release is implied by this specification.
