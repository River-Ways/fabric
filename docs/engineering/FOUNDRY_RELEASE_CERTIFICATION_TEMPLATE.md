# Avenize Foundry Release Certification Record

> One record per release candidate. This document records evidence and decisions; it does not itself authorize a production action.

## 1. Candidate identity

- **Certification ID:**
- **Product / module:**
- **Release version:**
- **Source repository:**
- **Source branch:**
- **Exact candidate commit SHA:**
- **Target environment:** Preview / Staging / Production
- **Release owner:**
- **Independent reviewer:**
- **Proposed release window:**

## 2. Change summary

**Customer/business outcome:**

**Included changes:**

**Excluded changes:**

**Affected surfaces:** Routes / modules / DB / RLS / RPC / events / jobs / entitlements / billing / payments / providers / mobile / analytics / infrastructure

**Compatibility assessment:**

## 3. Risk and impact

| Dimension | Assessment | Evidence / rationale |
|---|---|---|
| Customer data | None / Read / Write / Delete | |
| Authorization / tenant isolation | None / Low / High | |
| Payments / financial | None / Yes | |
| External side effects | None / Email / Webhook / Provider / Other | |
| Database migration | None / Additive / Contract / High-risk | |
| Availability / performance | Low / Medium / High | |
| Reversibility | Reversible / Forward recovery / Irreversible | |

**Overall risk:** R0 / R1 / R2 / R3 / R4 / R5

## 4. Required evidence

Every result must identify the exact candidate SHA. A queued job is not a pass. A successful build is not a production verification.

| Gate | Required evidence | Result: PASS / FAIL / BLOCKED / N/A | Run URL / artifact / notes |
|---|---|---|---|
| Scope and acceptance | Acceptance criteria and affected-surface map | | |
| Typecheck and lint | Exact-head results | | |
| Unit and contract tests | Targeted and regression results | | |
| Browser / UX / accessibility | Relevant user journeys and states | | |
| Security / authorization | Positive and negative controls, RLS/tenant tests | | |
| Data / migration | Isolated clean apply and upgrade rehearsal | | |
| Integration / provider | Contract, sandbox, idempotency and failure proof | | |
| Build / artifact | Exact-head build and artifact integrity | | |
| Preview isolation | Non-production backend identity and credential-scope proof | | |
| Independent review | Reviewer, findings, resolution evidence | | |
| Operational readiness | Monitoring, support owner, incident route | | |
| Rollback / recovery | Tested rollback or safe forward-recovery procedure | | |

Mark N/A only with a reason. Do not waive a failed security, data, payment or tenant-isolation control without an explicit risk decision by the authorized owner.

## 5. Environment and deployment controls

- **Candidate Preview URL:**
- **Preview backend identity (non-secret project ref):**
- **Production backend identity (non-secret project ref):**
- **Preview and Production refs differ:** YES / NO / NOT VERIFIED
- **Environment variables scoped correctly:** YES / NO / NOT VERIFIED
- **No production customer data in Preview:** CONFIRMED / NOT CONFIRMED
- **Secrets absent from client bundle/logs:** CONFIRMED / NOT CONFIRMED
- **Production release workflow:** exact workflow and manual approval condition
- **Production target / domains:**
- **Deployment owner:**

## 6. Rollback and incident readiness

**Rollback trigger:**

**Rollback steps:**

**Database implications:**

**If rollback is unsafe, forward-recovery steps:**

**Monitoring signals and thresholds:**

**Customer support / escalation owner:**

**Incident communication plan:**

## 7. Authorization decision

This record does not grant permission for production actions. The authorized release owner must separately confirm the target, candidate SHA, customer impact, migration/payment implications, and rollback path.

- [ ] Preview validation only.
- [ ] Production release proposed.
- [ ] Production release explicitly approved by authorized owner.
- [ ] Production release not approved / blocked.

**Approver identity / role:**

**Approval reference / timestamp:**

**Approved exact SHA:**

**Approved target environment:**

Any change to the candidate SHA, target, migration, secrets, DNS, traffic, or financial behavior invalidates the relevant approval and requires reassessment.

## 8. Post-release verification

| Check | Expected | Observed | Result / evidence |
|---|---|---|---|
| Deployment identity | Exact approved SHA | | |
| Health / availability | Healthy | | |
| Authentication / authorization | Expected role boundaries | | |
| Critical customer journey | Successful | | |
| Tenant isolation | No cross-tenant access | | |
| Payment / provider (if applicable) | Correct idempotent outcome | | |
| Error / latency signals | Within accepted bounds | | |
| Support / incident readiness | Owner reachable | | |

## 9. Final state

Choose exactly one:

- [ ] IMPLEMENTED — source change exists.
- [ ] TESTED — required automated/manual tests pass.
- [ ] INDEPENDENTLY VALIDATED — separate review and negative controls pass.
- [ ] INTEGRATED — accepted into the controlled integration branch.
- [ ] CERTIFIED — all required release evidence and approvals recorded.
- [ ] RELEASED — deployment completed to the named environment.
- [ ] MONITORED — post-release health and customer impact reviewed.
- [ ] BLOCKED — state the unmet gate(s).

**Final decision:**

**Open blockers:**

**Evidence owner:**

**Next review date:**

---

**Certification rule:** no state is inferred from another. Only the approved exact commit can be certified or released. Production data, payments, secrets, DNS/domain, traffic and paid infrastructure actions remain separately authorized.
