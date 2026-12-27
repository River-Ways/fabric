# World-Class Engineering Programme — Ads Gate Non-Interference

**Status:** Binding execution constraint for the engineering-excellence programme  
**Scope:** All work undertaken to raise Avenize applications and services to the L5 engineering standard  
**Protected workstream:** Avenize Ads Gate readiness, evidence, deployment and certification

## 1. Governing rule

The World-Class Engineering Programme must not disrupt, delay, weaken, reset, invalidate or silently expand the scope of the Ads Gate.

The Ads Gate remains an independently governed, protected release workstream. Its existing acceptance criteria, evidence, blockers, sequencing and required approvals remain authoritative unless the Ads Gate owner explicitly changes them.

This document is an execution guardrail. It does not amend, supersede or weaken the Product Constitution, Excellence Constitution, Ads Gate criteria, release controls or existing production safeguards.

## 2. Protected assets

Unless a change is explicitly required for the Ads Gate and authorised through its own workflow, the excellence programme must not modify:

- Ads Gate source checks, scripts, tests, fixtures or acceptance criteria.
- Consent, analytics, advertising, attribution, pixel or conversion-tracking behaviour.
- Ads Gate evidence, certification records, closeout registers or blocker classifications.
- Payment, checkout, subscription, entitlement or webhook paths that form part of Ads Gate proof.
- Deployment workflows, hosting configuration, environment variables, secrets, DNS, domains or production traffic routing used by the Ads Gate.
- Ads Gate-specific CI jobs, required checks, branch protections or release sequencing.

A broad refactor, formatting pass, dependency upgrade or "cleanup" is not an exception.

## 3. Isolation requirements

1. Excellence-programme work must use a dedicated branch and pull request, separate from Ads Gate implementation and closeout work.
2. Do not commit excellence-programme changes directly to `main`.
3. Do not combine Ads Gate fixes and unrelated excellence work in one pull request.
4. Do not change Ads Gate acceptance criteria to make a new engineering gate pass.
5. Do not make Ads Gate evidence stale by changing the code or configuration it certifies.
6. Do not run broad automated rewrites across protected Ads Gate files.
7. Prefer additive documentation, isolated tooling and scoped checks. Any shared CI or architecture change requires a documented impact assessment before implementation.
8. If an excellence requirement conflicts with Ads Gate readiness, preserve the Ads Gate state and defer the conflicting change.

## 4. Required impact assessment

Before any proposed change that could touch shared code, dependencies, CI, build configuration, hosting, database schema, authentication, payments, analytics or consent, record:

- Exact files and systems affected.
- Whether any protected Ads Gate asset is in scope.
- Expected effects on Ads Gate acceptance tests and existing evidence.
- Security, deployment and rollback risks.
- A test plan demonstrating non-interference.

If the impact cannot be bounded confidently, do not proceed in the excellence workstream. Escalate it for a separate decision.

## 5. Verification before integration

Before an excellence-programme pull request can be considered for integration:

- Confirm the diff contains no unintended Ads Gate changes.
- Run the checks relevant to the changed files and affected journeys.
- Run the applicable Ads Gate regression checks against the candidate integration state when technically available.
- Compare Ads Gate results with the recorded baseline; investigate any changed result.
- Confirm no Ads Gate evidence, blocker, approval or release state was silently changed.
- Record test output, commit SHA and any unverified conditions.

A successful build alone does not prove non-interference. If an applicable Ads Gate check cannot be run, report it as **NOT TESTED**; do not infer a pass.

## 6. Scheduling and resource protection

- Ads Gate critical-path work retains its existing priority and authorised resources.
- Excellence work must not consume a required Ads Gate release window or block its deployment and verification sequence.
- Shared contributors must make workstream boundaries and handoffs explicit.
- Do not declare the Ads Gate delayed, cleared, failed or complete based on activity in the excellence programme.

## 7. Stop conditions

Stop the excellence change and preserve the last known-good state if:

- A protected Ads Gate test regresses.
- Consent or tracking behaviour changes unexpectedly.
- Payment, attribution or conversion evidence changes unexpectedly.
- A deployment, secret, environment or DNS dependency is affected unexpectedly.
- Existing Ads Gate evidence becomes invalid or ambiguous.
- The change introduces an unbounded production or customer-impact risk.

Record the finding and route the remediation through the Ads Gate workstream. Do not conceal the regression by weakening a test or changing its expected result.

## 8. Completion condition

The excellence programme may progress independently only while Ads Gate non-interference is demonstrated.

Every relevant change must carry an explicit status:

- **ISOLATED** — scoped away from protected Ads Gate assets.
- **VERIFIED NON-INTERFERING** — applicable checks and diff review show no regression.
- **NOT TESTED** — evidence is unavailable; no pass is claimed.
- **REGRESSION** — an Ads Gate behaviour, test or evidence item changed adversely; stop and escalate.

**Final rule:** Improve the engineering system around the Ads Gate without destabilising the Ads Gate itself. Protect its evidence, protect its critical path, and never trade release readiness for unrelated engineering progress.
