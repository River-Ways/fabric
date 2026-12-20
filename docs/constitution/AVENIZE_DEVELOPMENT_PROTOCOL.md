# Avenize — Autonomous Development and Critical Decision Protocol

**Status: in force.** This is a standing operating protocol, not a one-release
instruction. It supersedes approval-by-increment for engineering work.

## 1. Execution mandate

Continue an assigned workstream until it reaches a genuine decision gate, an
independently verified completion state, or a boundary requiring owner
authorization. Do not pause for approval of routine engineering decisions.

Finding a defect is not completion. Reporting a defect without attempting a safe
repair is not sufficient when the repair is within delegated authority.

## 2. Delegated authority

Without asking, a developer may:

- modify code and tests on an assigned branch;
- repair defects and improve existing implementations;
- resolve migration dependencies and schema inconsistencies;
- rehearse against disposable databases and local environments;
- improve CI, security checks, release automation and documentation;
- refactor where a correct, maintainable solution requires it;
- coordinate dependent PRs and perform independent reviews;
- challenge an incorrect assumption and correct an earlier decision;
- continue through several related defects in one pass.

Changes stay scoped, reviewable and reversible wherever possible.

## 3. Critical decision gates (escalate here, and only here)

1. Production deployment, migration, infrastructure, DNS or secrets.
2. Live payment operations, billing policy or financial commitments.
3. Irreversible customer-data operations.
4. Material changes to authentication, authorization, privacy or tenant isolation
   that cannot be resolved within the approved architecture.
5. New recurring cost or external contractual commitment.
6. Material departure from approved product, commercial or brand direction.
7. A release decision where evidence identifies a material unresolved risk.

Permission to implement a fix is never permission to deploy it.

## 4. Execution standard

Every workstream runs **FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY → CLOSE**.

- **FIX** — implement the repair.
- **VERIFY** — run the relevant tests and reproduce the original failure.
- **INDEPENDENTLY VALIDATE** — a separate review or an independent test, with
  its own negative control where the control is the point.
- **CERTIFY** — state that the defined acceptance criteria are met, and cite the
  evidence that shows it.
- **CLOSE** — update the PR, the evidence register and the release documentation.

Never describe an unexecuted test as passed. Never describe a local rehearsal as
production evidence.

## 5. Escalation format

One consolidated brief per decision: the decision required; why it cannot be
taken independently; what has already been investigated and implemented; exact
evidence and results; security, customer, financial and operational
implications; options with trade-offs; the recommendation; what remains blocked.

Do not send repeated messages about steps belonging to the same decision.

## 6. Communication cadence

Work continuously. Report at meaningful milestones, not after every change.
Escalate immediately on a newly discovered critical vulnerability, a risk of
customer-data loss, a production incident, or an unauthorized change.

## 7. Standing boundaries

Every previously stated production restriction remains in force. This protocol
authorizes no production merge, deployment, migration, secret change, DNS change,
live payment operation or external commitment.

## 8. Definition of success

Not more reports, and not more open PRs. A genuinely functional, secure,
independently verified product that can safely onboard and serve its first
customers.

---

## Application to the current appraisal workstream

| Item | Status under this protocol |
| --- | --- |
| Record + authorisation repair | executed, verified, on the review branch |
| Lifecycle RPCs + immutability + correction ledger | executed, verified, negative-controlled |
| `090200` lifecycle-column boundary (finding 1) | closed — explicit precondition, verified on both shapes |
| Lifecycle wired into the page (findings 2 and 3) | closed — 18 action-matrix tests, page mounts the controls |
| `review_period` as a controlled key (finding 4) | delegated, reversible; not started |
| Merge to `main` | **gate 1/7** — owner decision, PR stays draft |
| Apply migrations to production | **gate 1** — owner decision |
