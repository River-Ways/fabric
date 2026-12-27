# ACES-001 — Avenize Complete Engineering Standard

**Version:** 1.0  
**Status:** Proposed for repository adoption  
**Owner:** Avenize engineering governance  
**Governing destination:** AMDCB-001 — Avenize Master Destination & Closure Blueprint  
**Orchestration:** ACE-001 — Evidence-Driven Orchestration  
**Execution:** Mouse → Maize → Cheese

## 1. Purpose

ACES-001 defines how Avenize engineering work is framed, designed, implemented, verified, integrated, released and sustained. It joins complementary disciplines into one operating system. It does not replace existing CI, security, database, UX, performance, deployment or governance controls; it makes their responsibilities and evidence traceable.

The governing objective is to deliver the intended business outcome with the fewest necessary changes, shortest safe elapsed time, lowest avoidable cost and strongest independently verifiable evidence.

## 2. Authority and relationship

The authority order is:

1. **AMDCB-001:** what business outcomes and destination requirements must exist.
2. **ACES-001:** the engineering disciplines and mandatory controls used to deliver them.
3. **ACE-001:** orchestration, prioritisation, dependency management, evidence integrity and closure accounting.
4. **Mouse → Maize → Cheese:** the practical execution cycle for each work item.
5. **Existing domain standards and CI gates:** concrete controls for security, database, UX, performance, build, release and operations.

A lower-level process cannot weaken a higher-level acceptance requirement. Existing domain gates remain authoritative for their specific technical risks.

## 3. Integrated disciplines

| Discipline | Engineering responsibility | Minimum controls |
|---|---|---|
| Systems engineering | Design for the whole product and its interactions | System boundary, component map, interface contracts, dependency and impact analysis |
| Requirements engineering | Define the outcome before implementation | Stable requirement ID, measurable acceptance criteria, scope/non-goals, traceability |
| Reliability engineering | Prevent repeat failure and design recovery | Failure-mode review proportional to risk, fault isolation, retry/idempotency, recovery and regression controls |
| Verification and validation | Prove correctness and fitness for purpose | Test strategy, negative controls where useful, independent validation, exact-SHA evidence |
| Release engineering | Deliver the verified artifact safely | Reproducible build, environment/configuration checks, release gates, rollback plan, post-deploy check |
| Operations engineering | Sustain the delivered outcome | Ownership, monitoring, alert/runbook, incident path, service review and operational handover |
| Security engineering | Protect identities, tenants, data and infrastructure | Threat/risk review, least privilege, secret handling, authorization tests, security gate evidence |
| Performance engineering | Meet user-facing and resource budgets | Baseline, workload/critical-path measurement, regression threshold, cost awareness |
| Configuration and change engineering | Control drift and risky changes | Versioned configuration, migration/change plan, compatibility, approval boundary and rollback |
| Risk engineering | Make uncertainty and failure impact explicit | Severity/likelihood, blast radius, mitigation, residual risk and named acceptance owner |
| Evidence engineering (ACE-001) | Make every completion claim auditable | Evidence type, exact SHA/environment, timestamp, artifact, limitations and reviewer |

Controls are risk-weighted. A typo does not need a full FMEA; a tenant-isolation or payment change does. The task owner must record why a control is not applicable rather than silently omitting it.

## 4. Required work-item contract

No engineering task enters active implementation without:

- **CHEESE:** intended customer/business outcome and linked requirement IDs.
- **Acceptance:** observable pass conditions and explicit non-goals.
- **MOUSE:** observed symptom, reproduction, root-cause hypothesis and available evidence.
- **System impact:** affected components, interfaces, data, users, environments and dependencies.
- **Risk:** security, privacy, tenant, payment, data-loss, availability, performance and cost implications.
- **Shortest safe path:** smallest effective change, sequencing, parallelisable work and exclusions.
- **MAIZE:** implementation plan, owner and regression protection.
- **PROVE:** targeted tests, negative controls where appropriate, and independent verification.
- **INTEGRATE:** end-to-end journey and cross-component compatibility.
- **RELEASE:** exact artifact, environment, release approval and rollback decision when release is in scope.
- **OPERATE:** monitoring, owner, runbook, incident route and handover when the change affects a running service.
- **CERTIFY / LEARN:** evidence-backed final state, residual risk and durable regression protection.

Use `docs/engineering/ENGINEERING_WORK_ITEM_TEMPLATE.md` for the standard work record.

## 5. Lifecycle and state integrity

The canonical work states are:

`NOT STARTED → IN PROGRESS → IMPLEMENTED → VERIFIED → INTEGRATED → RELEASED → CERTIFIED`

Rules:

- States are evidence gates, not progress labels. A commit alone supports at most IMPLEMENTED.
- VERIFIED requires the named checks to pass on the stated SHA and environment.
- INTEGRATED requires the complete affected journey and relevant component contracts to work together.
- RELEASED requires an approved release action and confirmation of the deployed artifact. A Preview is not production.
- CERTIFIED requires the required evidence pack, independent review where risk requires it, and explicit residual-risk disposition.
- Work may legitimately stop at INTEGRATED when release is not in scope. Do not claim RELEASED or CERTIFIED by implication.
- BLOCKED, NOT RUN and inconclusive outcomes never count as PASS.
- A historical pass does not prove the current commit.

## 6. Verification and evidence contract

Every evidence record must identify:

1. Requirement or work-item ID.
2. Evidence class: SOURCE, AUTOMATED TEST, CI EXACT-SHA, PREVIEW, PRODUCTION, HUMAN / CUSTOMER or LEGAL REVIEW.
3. Repository SHA when applicable; exact SHA is mandatory for CI and Preview claims.
4. Environment and configuration context.
5. What was actually observed and the test method.
6. Result: PASS, FAIL, BLOCKED or NOT RUN.
7. UTC timestamp and artifact reference.
8. Limitations — what the evidence does not prove.
9. Reviewer/observer and independence status where required.

Do not put credentials, raw secrets, personal customer data or sensitive scanner output in evidence records. Use redacted artifacts and access-controlled locations.

### Verification layers

- **Static/source:** source contracts, lint, types, schema references and policy checks.
- **Component:** unit tests and focused behavior.
- **Integration:** API, database, event, identity, tenant and provider contracts.
- **Journey:** real user/business workflows across affected components.
- **Independent validation:** a reviewer or observer checks the result without relying solely on the implementer's assertion.
- **Environment validation:** the exact built artifact is checked in the target environment.
- **Operational validation:** monitoring, alerts, recovery and support ownership are ready.

Not every task needs every layer. The task record must select the applicable layers and justify omissions by risk and scope.

## 7. Risk and approval boundaries

The following actions require explicit approval from the authorised owner before execution:

- Production DNS, domain routing, traffic cutover or production promotion.
- Production schema migration or destructive data operation.
- Customer or business data mutation outside approved reversible workflows.
- Live payment, refund or financial transfer.
- Secret disclosure, export or permission expansion.
- Paid platform/plan upgrade or new recurring cost.
- Disabling the existing production route or rollback capability.

Read-only inspection, local/disposable testing, code changes on an isolated branch, CI and Preview validation may proceed within the repository's existing permissions and safeguards.

For each high-risk change, record blast radius, reversibility, backup/rollback, approver and abort condition. If impact is unclear, stop before the irreversible action.

## 8. Release and operations contract

A release candidate must be tied to one immutable commit SHA and one identifiable artifact. Required checks must run against that same SHA; results from a different commit cannot be combined into a synthetic green result.

Before release, record:
- target environment and configuration source;
- required CI/security/database/UX/performance checks;
- known failures, waivers and residual risks;
- migration compatibility and data safety;
- rollback trigger, owner and executable procedure;
- support/incident ownership and monitoring.

After release, verify the live user journey and observe the agreed health signals. A successful deployment command is not proof that customers can use the outcome.

## 9. Reuse before invention

Before adding a new test, script, dashboard, workflow or checklist:
1. Search existing Avenize controls and identify the owning gate.
2. Reuse or extend the existing control when it covers the same risk.
3. Add a new control only for a demonstrated gap.
4. Keep one canonical result and link consumers to it; do not duplicate status ledgers.
5. Ensure the control actually runs in CI or an owned operational process.

The ACES policy gate validates this standard's own contract. It does not certify product readiness, production security, deployment success or customer outcomes. Those claims require their domain-specific evidence.

## 10. Engineering decision rules

- Prefer the smallest complete fix over broad rewrites.
- Fix root causes, not symptoms; prove the regression test detects the original defect.
- Parallelise only independent work with explicit interfaces and owners.
- Preserve negative controls when they establish that a test can detect the defect.
- Do not weaken a test, acceptance criterion or security control to obtain a green result.
- Treat unknown as unknown, not zero or PASS.
- Keep customer data, test data and synthetic fixtures distinguishable.
- Track blockers with an owner, next action and evidence needed to clear them.
- Stop when the intended outcome is proven; move unrelated improvements to a separate backlog.

## 11. Adoption and enforcement

ACES-001 is adopted incrementally:

1. The contract validator checks required discipline IDs, lifecycle, evidence vocabulary and approval boundaries.
2. The engineering work-item template makes task framing and closure consistent.
3. The CI job prevents silent drift in the standard itself.
4. Existing CI gates remain the enforcement points for their technical domains.
5. New domain-specific controls are introduced only when a requirement gap is demonstrated.
6. Active Avenize work is progressively mapped to AMDCB-001 requirements and the work-item contract.

The first CI gate is intentionally narrow: it validates governance integrity and the work-item/evidence contract. It does not claim to validate every engineering discipline automatically.

## 12. Completion definition

An engineering item is complete only to the highest state supported by current evidence. The final record must make clear:

- what business outcome changed;
- which requirements it satisfies;
- what was changed and on which SHA;
- which tests and independent checks ran;
- whether integration and release occurred;
- what operational controls now own it;
- what remains blocked, unverified or risky.

**The standard rewards demonstrated outcomes, not engineering activity.**
