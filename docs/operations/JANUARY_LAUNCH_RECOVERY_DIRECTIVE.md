# January 2027 Customer Launch Recovery Directive

Issued: 18 December 2026 · Supersedes engineering-first prioritisation until the launch gate closes
Companion documents: `LAUNCH_BLOCKER_REGISTER_2026-12-18.md`, `docs/engineering/INTELLIGENT_ENGINEERING_ADOPTION_POLICY.md`

## 1. Why this directive exists

Avenize is more than two months behind its marketing programme. Engineering activity has consumed the
capacity that should have gone into customer discovery, acquisition and learning. That is a business
failure, not an engineering one, and it must be corrected now rather than after the next milestone.

The objective is not another engineering milestone. It is **real businesses using Avenize in January 2027**.

Engineering continues — but only in service of a safe launch. Marketing, customer conversations and
onboarding restart immediately, in parallel, not after the engineering work finishes.

## 2. The correction

| Old operating assumption | Corrected operating assumption |
|---|---|
| Engineering readiness is the business objective | Customers using the product is the business objective |
| Marketing starts when engineering finishes | Marketing and engineering run in parallel from today |
| Every standard should be fully implemented | Only the controls that protect customers, data, payments and reliability are launch-blocking |
| Progress = engineering tasks closed | Progress = qualified leads, conversations, onboarded businesses, paying customers |
| Import mature repositories to move faster | Study them, adapt the principle, implement natively (adoption policy) |

## 3. Three parallel tracks

### Track A — Launch blockers (engineering, critical only)

Work that could prevent a safe, functioning customer launch:

1. Authentication, session lifecycle and account recovery.
2. Database integrity, tenant isolation and authorization.
3. Critical security vulnerabilities and public-surface abuse control.
4. Signup, email verification and onboarding.
5. Transactional email delivery.
6. Deployment, monitoring, rollback and recovery.
7. Essential billing and entitlement integrity (no live payment-mode changes).

Track A is the only engineering work that may displace a marketing task. Everything else is Track C.

### Track B — Marketing recovery (starts today)

1. Restore the campaign schedule and the public marketing surface.
2. Make the landing page and lead capture actually work end to end.
3. Resume customer conversations and demonstrations.
4. Collect real user feedback and resolve what it reveals.
5. Build the early-access pipeline.
6. Prepare launch content and demo material.

Track B may not be blocked by Track C work, and may only be blocked by a Track A dependency that is
named, owned and dated.

### Track C — Engineering maturity (parallel, never blocking)

Remaining standards adoption, extra automation, broader observability, extended accessibility and
advanced compliance. Track C items are deferred by default when they compete with A or B.

## 4. Schedule

| Window | Business objective |
|---|---|
| 18–21 Dec | Reconcile existing work, restart marketing, resume customer outreach |
| 22–26 Dec | Close critical defects, prepare onboarding and campaign material |
| 27–31 Dec | Verify launch-critical journeys, finalise the early-customer pipeline |
| 1–7 Jan | Controlled launch preparation and final acceptance |
| 8–14 Jan | First real customer onboarding, subject to the safety gates |
| 15–31 Jan | Learn from customers, improve conversion, expand acquisition |

These are targets, not guarantees. A date slipping is reported as a slip with its cause — never
absorbed silently by relabelling work as complete.

## 5. What we measure

Business progress, not engineering throughput:

- Qualified leads captured.
- Customer conversations completed.
- Demonstrations delivered.
- Signups completed.
- Businesses that complete onboarding.
- Customers who actually use the product in week one.
- Feedback items raised and resolved.
- Prospect → paying-customer conversion.

Avenize must show evidence of demand, not only evidence that we can build software.

## 6. Rules of engagement

Every task carries: one accountable owner, defined scope, acceptance criteria, a deadline, verification
evidence, and independent review where risk warrants it.

Status vocabulary, in order — a task is never CLOSED because someone says so:

`PLANNED → IMPLEMENTED → TESTED → INDEPENDENTLY VERIFIED → CERTIFIED → RELEASED → CLOSED`

Blocked work names the exact dependency and the responsible party, and is marked `BLOCKED_EXTERNAL`.

Standing prohibitions: no feature expansion outside Track A, no wholesale repository imports, no new
infrastructure, no weakening of gates or security controls, and no production deployment, migration,
secret, DNS or payment-configuration change without explicit owner authorization.

## 7. Reference and standards adoption map (capped at 3–4 working days total)

| Resource | What we adopt | Budget |
|---|---|---|
| obra/superpowers | Execution discipline for AI developers; runtime activation must be proven, not assumed | Verify activation only |
| OWASP ASVS | Applicable authentication, authorization, tenant-isolation and abuse-control requirements, expressed as our own tests | ≤ 1 day |
| OpenSSF Scorecard | Run against Avenize; address critical findings only | ≤ ½ day |
| Engineering handbook patterns | Templates and directory conventions that fit our existing structure | ≤ 1 day |
| GitHub workflows | Reuse relevant CI checks in our existing gates | ≤ 1 day |
| Production-readiness checklists | Launch, rollback and recovery checklists we can execute | ≤ ½ day |

Anything that cannot be finished inside the cap is deferred to Track C or recorded as excluded with a
reason, per the adoption policy.

## 8. Engineering closeout by 31 December

By 31 December, engineering must deliver:

1. One trustworthy register with no duplicate or ownerless work.
2. Every critical defect either fixed and independently verified, or explicitly blocked with impact.
3. A tested Customer One journey in a safe environment.
4. Evidence-backed Customer One and Ads Gate decisions.
5. A controlled release path with no unauthorised production change.
6. A short, honest carry-over list.

## 9. Final principle

Do not optimise for the number of engineering tasks completed. Optimise for a safe, working product
that real customers can discover, understand, adopt and benefit from.

Engineering supports the business. It must not indefinitely delay the business.
