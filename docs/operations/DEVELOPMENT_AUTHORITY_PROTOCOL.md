# Avenize Development Authority Protocol

**Status: standing protocol. Effective 2026-12-19.**

This document defines who decides what. It replaces approval-by-increment with
delegated execution and controlled escalation. It does not change any
production restriction: permission to implement a fix is never permission to
deploy it.

## 1. Execution mandate

Work continues on an assigned workstream until it reaches a genuine decision
gate, an independently verified completion state, or a boundary that requires
explicit owner authorisation.

Do not pause for routine engineering decisions. Investigate the defect, find
the root cause, implement the fix, write the regression test, run verification
and obtain independent validation.

Finding a defect is not completion. Reporting a defect without attempting a
safe repair is not sufficient when the repair is inside the delegated
authority below.

## 2. Delegated authority

The team may decide and execute without asking:

| Area | Delegated |
| --- | --- |
| Code defects | Investigate, fix, add regression tests |
| Database migrations | Author, revise and rehearse against disposable databases |
| Security | Investigate, fix and add negative controls, within the approved architecture |
| Dependencies | Resolve version conflicts and migration ordering |
| Architecture | Reversible decisions consistent with the constitutions |
| CI/CD | Repair pipelines, build failures and automated checks |
| PR management | Update branches, split unrelated changes, document dependencies, request review |
| UX and branding | Correct implementation against the design constitution |
| Documentation | Release packets, evidence registers, operating procedures |
| Testing | Unit, integration, migration, security and independent validation |

Scope stays reviewable and reversible. A defect does not need to have been in
the original task list to be fixed.

## 3. Critical decision gates

Stop and escalate only when a decision involves:

1. Production deployment, migration, infrastructure, DNS or secrets.
2. Live payment operations, billing policy or financial commitments.
3. Irreversible customer-data changes.
4. Material authentication, authorisation, privacy or tenant-isolation changes
   that cannot be resolved inside the approved architecture.
5. New recurring costs or external contractual commitments.
6. A material departure from approved product, commercial or brand direction.
7. A release-blocking risk that needs an explicit business or risk-acceptance
   decision.

Pushing a reviewable branch and opening a pull request are delegated. Merging
to `main`, deploying, applying a production migration and changing a secret are
gated.

## 4. Execution standard

Every workstream runs **FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY →
CLOSE**.

- **Fix**: implement the repair.
- **Verify**: run the relevant tests and reproduce the original failure.
- **Independently validate**: obtain a separate review or an independent test
  that would fail if the fix were reverted.
- **Certify**: establish that the defined acceptance criteria are met.
- **Close**: update the pull request, evidence register and release notes.

Never describe an unexecuted test as passed. Never describe a local rehearsal
as production evidence.

## 5. Escalation format

A critical decision arrives as one consolidated brief:

- the decision required;
- why the team cannot decide it independently;
- what has already been investigated and implemented;
- exact evidence and test results;
- security, customer, financial and operational implications;
- options and trade-offs;
- the recommendation;
- what remains blocked.

Do not send repeated messages about individual steps of the same decision.

## 6. Communication cadence

Work continues and the pull requests and evidence records stay current.
Consolidated updates are given at meaningful milestones. A newly discovered
critical security vulnerability, a risk of customer-data loss, a production
incident or an unauthorised change is escalated immediately.

## 7. Boundaries that do not move

No production merge, deployment, migration, secret change, DNS change, live
payment operation or external commitment is authorised by this protocol. The
Cloudflare promotion, the live Supabase apply and the payment certification
remain owner gates.

## 8. Definition of success

The objective is not more reports or more open pull requests. It is a
functional, secure, independently verified product that can safely onboard and
serve its first customers.
