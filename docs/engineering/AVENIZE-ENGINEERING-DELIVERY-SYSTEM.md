# Avenize Engineering Delivery System

Status: Adopted for implementation; CI enforcement is introduced incrementally.
Scope: Avenize product engineering, AI-assisted delivery, QA, security, release operations and continuous improvement.

## Purpose

Deliver small, secure, customer-valued increments with short feedback loops. Use Extreme Programming (XP) practices as the engineering baseline and lightweight Agile planning for coordination. Do not introduce process for its own sake.

This is one operating system for the existing Avenize workforce. It does not create additional agent roles, duplicate project-management systems or override repository/domain constitutions.

The practical course sequence, role-based competency evidence and workforce pre-onboarding requirements are defined in [XP, Agile Learning and Workforce Pre-Onboarding](./XP-AGILE-LEARNING-AND-WORKFORCE-PRE-ONBOARDING.md). That pathway is internal workforce preparation, not a prerequisite imposed on customer onboarding.

## Non-negotiable delivery lifecycle

1. **Discover:** identify the user/business outcome, affected workflow, current behavior and evidence gap.
2. **Specify:** write a small story with observable acceptance criteria, explicit non-goals, risk and affected contracts.
3. **Plan:** identify dependencies, owner, reviewer, independent validator, verification commands and rollback/recovery considerations.
4. **Test first:** add or update the smallest meaningful failing test before implementation where practical. For defects, reproduce the defect and preserve a negative control when feasible.
5. **Implement in small batches:** keep changes reviewable, scoped and reversible. Prefer existing canonical entities, services, events and patterns.
6. **Pair and review:** use human/AI pairing for exploration and implementation; a separate reviewer challenges assumptions, security boundaries and edge cases.
7. **Integrate continuously:** run focused checks during work and the relevant full CI gates before requesting acceptance. Do not batch unrelated changes.
8. **Independently validate:** someone other than the implementer verifies acceptance criteria, regression behavior, tenant boundaries and evidence.
9. **Release safely:** release only through the approved pipeline and approval boundary. Verify the deployed SHA and real user journey where applicable.
10. **Learn:** record outcome, escaped defects, delays and follow-up improvements. Update this playbook only when evidence justifies a process change.

The required order is **FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY → CLOSE**. A plan, code diff, green build, agent assertion or mock is not proof of a working production journey.

## Existing workforce responsibilities

Keep the existing seven roles. Do not create extra agents to imitate Scrum roles.

| Existing role | Delivery accountability |
|---|---|
| Commander | Outcome, priority, scope, work sequencing and WIP limits |
| Product | User story, acceptance criteria, user value and product trade-offs |
| Engineer | Small implementation batches, tests, maintainability and technical notes |
| Security | Threat boundaries, authorization, tenant isolation, privacy and security verification |
| QA | Independent acceptance, regression, negative controls and evidence quality |
| Delivery | CI health, release readiness, observability, rollback and post-release checks |
| Integration lead | Dependency graph, cross-module impact, evidence ledger and closure reconciliation |

Every work item must identify an implementer and an independent validator. The implementer cannot be the sole certifier. When staffing makes independence impossible, mark certification **HUMAN REQUIRED** rather than self-approving.

## Work-item contract

Before implementation, capture:

- user/business outcome and affected persona/workflow;
- current behavior and source of truth;
- acceptance criteria that can be observed or tested;
- explicit non-goals and scope boundaries;
- affected modules, contracts, migrations, integrations and tenants;
- risk classification and required approvals;
- implementer, reviewer and independent validator;
- test-first/reproduction strategy and exact verification commands;
- release/rollback considerations when runtime behavior changes.

Keep work slices small enough to review and validate independently. Split work when it crosses unrelated domains, has unclear ownership or cannot be meaningfully verified as one increment.

## XP engineering practices

### Test-driven development

Use red → green → refactor for behavior changes where practical. Tests should assert business outcomes and invariants, not mirror implementation details. Include negative controls for security-sensitive fixes when feasible. Tests must isolate their fixtures and clean up their own residue.

### Pair programming and AI pairing

Pair for high-risk changes, unfamiliar domains, complex debugging and critical user journeys. AI may help explore, draft, test and review; its output is untrusted until checked. Pairing does not replace independent review or certification.

### Continuous integration

Integrate small changes frequently. CI must be deterministic, read-only by default and tied to the exact commit SHA. CircleCI is the intended target CI platform for Avenize. The current `main` branch still contains GitHub Actions workflows and has no `.circleci/config.yml`; therefore the migration is not yet evidenced as complete in this repository snapshot. Preserve the existing checks as a temporary safety net until CircleCI demonstrates equivalent or better build, typecheck, lint, unit/integration/E2E, security, schema, design/UX and preview-certification coverage on the exact same commit SHA. Then migrate required status checks and release orchestration deliberately, verify failure/retry and artifact behavior, and only then retire superseded workflows with explicit approval. Do not run two full heavy pipelines indefinitely or burn CI quotas through duplicate schedules. Neither CircleCI nor GitHub Actions receives production credentials or deploy authority through this playbook; production release remains separately approval-gated.

### Refactoring and technical debt

Refactor only with behavior-preserving tests and a bounded diff. Do not mix opportunistic cleanup with a release-critical fix unless required to remove the root cause. Record debt with impact and a concrete trigger for repayment; do not create speculative cleanup backlogs.

### Small releases and recovery

Prefer independently releasable increments. Production release remains a human-approved action. Verify the released SHA, health signals and relevant real journey. Have a documented rollback or forward-recovery path for material changes.

## Agile planning and flow

Use a lightweight weekly planning/review rhythm and short daily asynchronous updates when work is active. A sprint is a planning horizon, not a promise to ship unsafe work on a date.

- Prioritise by customer value, risk reduction, dependencies and time sensitivity.
- Limit active work; finish and validate before starting more parallel streams.
- Track blocked work with the precise missing dependency, owner and next action.
- Re-plan when evidence changes; do not preserve a sprint commitment at the expense of correctness.
- Demo working increments against acceptance criteria, using real data only where authorized. Never fabricate customer or production evidence.
- Retrospectives must produce at most a few owned, measurable improvements rather than an unbounded action list.

## Definition of done

A work item is **CLOSED** only when all applicable conditions are met:

- acceptance criteria are satisfied;
- implementation and tests are committed on the reviewed branch;
- relevant unit, integration, contract, security and browser checks pass;
- independent validation is recorded;
- no tenant, authorization, privacy, data-integrity or canonical-contract boundary was weakened;
- brand, accessibility, mobile and performance impact are checked when the changed surface requires it;
- release evidence identifies the exact SHA and distinguishes local/CI/preview/live/real-customer evidence;
- unresolved issues are listed as blocked, not verified or human-required;
- production changes have the required explicit approval.

Feature existence is not feature readiness. A local pass is not live proof. A successful deployment is not proof that a customer journey works.

## Delivery measures

Measure flow, quality and customer outcomes together. Establish baselines before setting numeric targets.

| Measure | What it tells us | Guard against |
|---|---|---|
| Lead time to accepted work | Time from commitment to independently accepted outcome | Hiding work before commitment |
| Cycle time by work type | Time actively spent delivering a slice | Comparing unlike work |
| Work in progress and blocked age | Congestion and unresolved dependencies | Optimising for low WIP while ignoring urgent work |
| Change failure and recovery rate | Release safety and operational resilience | Hiding incidents or discouraging releases |
| Escaped defects and recurrence | Customer-facing quality and root-cause effectiveness | Counting only reported defects |
| Review/integration wait time | Collaboration bottlenecks | Rushed or superficial reviews |
| Acceptance-criteria completion | Delivered user value | Writing trivial criteria |
| Test effectiveness | Whether tests catch meaningful regressions | Treating coverage percentage as quality |
| Customer journey success | Whether real users complete the intended outcome | Substituting demos, mocks or internal traffic |

Do not use lines of code, commits, tickets closed, agent output volume, deployment frequency or test coverage as standalone performance targets. Never reward an agent for self-certification or suppressing defects.

## Scaling policy

Start with one coordinated delivery flow and the existing workforce. Use Scrum-style sprint planning only where it improves prioritisation and feedback. Do not adopt SAFe roles, ceremonies or hierarchy by default. Consider additional coordination only when independently owned teams, cross-team dependencies and measurable integration costs make the overhead worthwhile.

## Adoption waves

1. **Engineering quality:** TDD/reproduction, small batches, pairing, review and CI evidence.
2. **Product/project flow:** outcome-based stories, acceptance criteria, WIP limits, dependency visibility and demos.
3. **People and organisational learning:** sustainable capacity, skill development, retrospectives and team health.
4. **Scaling:** only evidence-led coordination for multiple teams.

HR/People practices must respect employee privacy, role permissions and local employment obligations. Individual metrics must not become covert surveillance or simplistic performance scores.

## Avenize product implications

Apply the same principles to Avenize's Projects, Tasks, People, Calendar, Knowledge, Automations and Reports capabilities. Customer-facing workflows should adapt to business type, role, permissions, enabled modules and actual operating needs. Keep the experience lightweight: explain the next useful action, distinguish recommendations from requirements and preserve user control.

Do not build a second Agile product or duplicate canonical task/project records. Reuse existing Avenize domain models and workflows after verifying their contracts.

## Governance and change control

This playbook supplements, and never overrides, security/RLS, canonical data contracts, approved migrations, product/brand constitutions, deployment policy or explicit user approval boundaries. No secrets, production configuration changes, migrations, payments, deployments or merges are authorised merely by this playbook.

Record evidence in the existing work item/PR and integration evidence ledger. Keep the status vocabulary explicit: **PASS, FAIL, BLOCKED, NOT VERIFIED, HUMAN REQUIRED**.
