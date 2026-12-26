# ISMS Information Security Objectives and Measurement Plan

**Document ID:** ISMS-OBJ-001  
**Version:** 0.1 (proposed; baseline and targets require approval)  
**As-of date:** 2026-12-26  
**Status:** DRAFT — management approval required

## 1. Measurement rules

Objectives must be measurable, owned, monitored, communicated and updated. A metric is not proof of control effectiveness unless its population, denominator, period, source, exclusions and validation method are defined.

Targets below are proposed management targets, not claims of current performance. Baselines must be measured before the first formal reporting period. Where a target depends on risk appetite or legal obligations, management approval is required.

## 2. Proposed objectives

| ID | Objective / measure | Proposed target | Frequency | Accountable role | Evidence |
|---|---|---|---|---|---|
| OBJ-01 | Critical/high security risks have an owner, treatment, due date and current status | 100% assigned; no overdue critical risk without documented escalation and authorized decision | Monthly | ISMS Manager | Risk register history and approvals |
| OBJ-02 | Privileged and workforce access is reviewed | 100% of in-scope privileged accounts reviewed quarterly; leavers revoked within approved SLA | Quarterly / event-driven | IAM owner | Access export, review record, revocation test |
| OBJ-03 | Tenant isolation is tested | All defined cross-tenant negative test cases pass on each release candidate and after material authorization changes | Each release | Engineering security owner | Test plan, exact-SHA results, independent review |
| OBJ-04 | Security vulnerabilities are triaged and remediated | 100% of critical findings triaged within 1 business day; high within 5 business days; remediation/exception deadlines risk-approved | Weekly | Engineering owner | Scanner outputs, tickets, closure evidence |
| OBJ-05 | Production releases are traceable | 100% of releases linked to commit, review, required checks, environment and approver | Each release | Release owner | Deployment and CI records |
| OBJ-06 | Security incidents are handled through a tested process | 100% of reported incidents recorded and triaged; at least one tabletop exercise annually | Monthly / annual | Incident lead | Incident register, exercise report |
| OBJ-07 | Backup recoverability is demonstrated | All in-scope critical data stores have documented backup policy and successful restoration test at approved cadence | Quarterly (proposed) | Operations owner | Backup configuration, restore logs, reviewer |
| OBJ-08 | Supplier security is assessed | 100% of critical suppliers assessed before onboarding and reviewed at least annually | Quarterly tracking | Supplier owner | Supplier register, due diligence, contracts |
| OBJ-09 | Privacy rights requests are handled | 100% logged, identity-checked, routed and completed within applicable legal deadlines or documented exception | Monthly | Privacy owner | Rights register and case evidence |
| OBJ-10 | Security and privacy training is completed | 100% of in-scope personnel complete induction and annual refresher | Quarterly tracking | People / ISMS owner | Training records and assessment |
| OBJ-11 | Internal audit and corrective actions are completed | Approved annual audit programme completed; 100% of findings assigned an owner and due date | Quarterly | Internal audit lead | Audit programme, reports, action log |
| OBJ-12 | ISMS performance is reviewed by management | At least one formal management review annually and after material trigger events | Annual / event-driven | Top management | Agenda, inputs, decisions and actions |

## 3. Baseline and target approval

For each objective, the owner must record:
- Baseline value and measurement period.
- Data source and extraction method.
- Population and denominator.
- Target and rationale.
- Reporting frequency and escalation threshold.
- Named accountable person and delegated authority.
- Evidence location and reviewer.

The proposed targets must be reviewed against actual service capacity, customer commitments, legal deadlines and risk appetite. Legal deadlines always take precedence over internal targets.

## 4. Reporting and escalation

A monthly ISMS dashboard should report:
- Current and overdue risks by severity.
- Control implementation and verification status separately.
- Critical/high vulnerability ageing.
- Access review and leaver-revocation completion.
- Tenant-isolation and release-gate results.
- Incidents, response times and lessons.
- Backup and restore-test outcomes.
- Supplier review coverage.
- Privacy rights and breach-assessment status.
- Audit findings and corrective-action ageing.

A failed target must create a tracked corrective action or risk treatment. Metrics must not be improved by excluding failures without documented, approved methodology.

## 5. Approval

| Role | Name | Decision | Date |
|---|---|---|---|
| Founder / top management | Pending | Pending | Pending |
| ISMS Manager | Pending appointment | Pending | Pending |

## 6. Revision history

| Version | Date | Change |
|---|---|---|
| 0.1 | 2026-12-26 | Initial proposed objectives and measurement plan |
