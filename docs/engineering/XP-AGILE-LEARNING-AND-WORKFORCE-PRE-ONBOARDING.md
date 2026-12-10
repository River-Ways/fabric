# Avenize XP, Agile Learning and Workforce Pre-Onboarding

Status: Implementation baseline for the existing seven-role workforce.
Owner: Commander; coordination and evidence ledger: Integration lead.
Applies to: Engineering, Product, Security, QA, Delivery and integration work. It does not create new agent roles or a parallel training system.

## Purpose

Turn the Avenize Engineering Delivery System into observable team capability. Course completion is useful input, not proof that a person or agent can apply the practice. Every learning item therefore ends with a practical demonstration in the repository or an approved non-production exercise.

## Learning sequence and priority

| Priority | Course | Required audience | Outcome and evidence |
|---|---|---|---|
| P0 — first | XP for Software Teams | Engineer, QA, Security, Delivery; Product and Integration lead participate in the shared practices | Demonstrate test-first defect reproduction, a small red/green/refactor change, continuous integration against an exact SHA, and a reviewable increment. |
| P1 — next | Extreme Programming | Engineer, QA, Security, Delivery; Product and Integration lead understand the workflow | Demonstrate pairing, collective ownership with review boundaries, simple design, refactoring under tests, sustainable small releases and fast feedback. |
| P2 — next | Understand Agile Teams and Scrum | All seven existing roles | Demonstrate outcome-based backlog refinement, clear acceptance criteria, lightweight planning, WIP awareness, review/demo and retrospective actions without adding ceremony for its own sake. |
| P3 — later, conditional | SAFe Agile Foundations | Only when multiple independently owned teams and cross-team dependencies justify scaling | Explain the coordination concepts and identify which are unnecessary for Avenize's current single coordinated flow. No SAFe roles, ceremonies or hierarchy are adopted by default. |
| P4 — later, role-specific | Agile for HR Teams | People/HR workflow contributors and relevant Product, Security and QA reviewers | Demonstrate privacy-respecting people-process design, employee choice, role permissions, sustainable capacity and avoidance of covert surveillance or simplistic individual scoring. |

Use the named courses in this order. The organisation may choose an accessible provider; this document does not imply that a course has been purchased, assigned, completed or certified. Record the actual provider, learner, completion date and verifiable completion evidence when known.

## Shared pre-onboarding requirement

Before a new workforce participant receives repository or system access:

1. **Identity and sponsorship:** confirm the participant's identity, accountable sponsor, intended existing role and business need. Do not create a new role to accommodate a tool.
2. **Scope and least privilege:** document the repositories, environments, tools and data classes needed. Grant the minimum access; production credentials, customer data, payment operations and deployment authority are excluded unless separately approved.
3. **Security and privacy induction:** acknowledge secret handling, phishing/social engineering, tenant isolation, data minimisation, safe browser/computer use, incident escalation and the prohibition on copying customer or production data into unapproved environments.
4. **Delivery-system orientation:** read the Engineering Delivery System, this learning path and the Agent Engineering Harness. Confirm the FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY → CLOSE sequence and that implementers cannot self-certify.
5. **Tool and environment readiness:** verify approved account access, MFA where supported, local setup, repository branch protections and read-only defaults. Never request or share passwords, personal access tokens or raw secrets in onboarding records.
6. **Practice before consequential work:** complete a non-production exercise: write acceptance criteria, reproduce a small defect with a failing test, implement a minimal fix, run focused checks, request an independent review and record exact-SHA evidence.
7. **Access decision:** the sponsor confirms the scope and readiness. Missing training, identity, least-privilege or security prerequisites remain BLOCKED; do not silently grant broader access.

This is workforce pre-onboarding, not a new customer signup requirement. Customer onboarding must remain a separate product journey and must not inherit internal training gates.

## Role application (existing seven roles only)

| Existing role | Required application |
|---|---|
| Commander | Prioritise customer outcomes, keep WIP bounded, remove blockers and ensure explicit approval boundaries. |
| Product | Write user-centred stories, observable acceptance criteria, non-goals and value-based trade-offs. |
| Engineer | Apply TDD, pairing, small batches, maintainable implementation and CI. |
| Security | Threat-model changes, verify authorization/RLS, privacy and negative controls; never trade security for a green check. |
| QA | Independently validate acceptance, regressions, edge cases and negative controls; distinguish mocks from real evidence. |
| Delivery | Maintain exact-SHA CI, release/rollback discipline, observability and post-release verification. |
| Integration lead | Map dependencies, coordinate cross-module contracts and maintain the evidence ledger and closure reconciliation. |

A participant may contribute across disciplines, but accountability and independent validation remain explicit. If an independent validator is unavailable, record HUMAN REQUIRED; do not self-approve.

## Practical competency checklist

A learning item is complete only when the relevant participant can demonstrate the applicable practices:

- [ ] Translate a business/user outcome into testable acceptance criteria and explicit non-goals.
- [ ] Reproduce a defect and add a meaningful failing regression test before the fix where practical.
- [ ] Implement a small change and refactor without changing the accepted behavior.
- [ ] Pair or conduct a documented review that challenges assumptions and edge cases.
- [ ] Run relevant tests and CI on the exact commit SHA; report failures honestly.
- [ ] Validate security, tenant boundaries, privacy and negative controls when relevant.
- [ ] Obtain independent validation and preserve evidence.
- [ ] Explain why a local pass, mock, preview or successful build is not live/customer proof.

## Evidence and status

Record evidence in the existing work item/PR and integration evidence ledger. Use only these states:

- **PASS:** the stated competency is demonstrated with inspectable evidence.
- **FAIL:** the exercise or required control did not pass.
- **BLOCKED:** a named prerequisite, access approval or dependency is missing.
- **NOT VERIFIED:** evidence has not been collected or cannot be inspected.
- **HUMAN REQUIRED:** the decision or independent certification requires an authorised person.

Minimum evidence fields: participant or role, course/provider (if applicable), learning item, exercise/commit SHA, verification command or review record, independent validator, date, result and unresolved follow-up. Do not store credentials, sensitive personal information or unnecessary employee-performance data.

## Adoption and review

1. Start with P0 and the practical exercise; then complete P1 and P2 in order.
2. Apply the practices directly to active Avenize work; do not pause customer onboarding or safe delivery to complete unrelated coursework.
3. Defer P3 and P4 until their stated conditions/audiences apply.
4. Review this pathway after the first practical cohort and update it only from observed friction, quality outcomes and participant feedback.

No training record authorises a merge, production configuration change, migration, payment, deployment or customer-data access. Those actions retain their separate approval and security controls.
