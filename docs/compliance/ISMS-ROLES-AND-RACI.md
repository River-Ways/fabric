# ISMS Roles, Responsibilities and RACI

**Document ID:** ISMS-GOV-001  
**Version:** 0.1 (proposed; appointments pending)  
**Status:** DRAFT — top-management approval required

## 1. Purpose

Define the governance roles and decision rights required to operate the Avenize ISMS. Role descriptions do not establish that a person has been appointed. Named owners, deputies, competence and delegated authority must be recorded before the relevant control is treated as assigned.

## 2. Governance principles

- Top management remains accountable for ISMS direction, resources, policy, scope and management review.
- Each control and risk has one accountable owner, even where several teams contribute.
- Control operators must retain evidence of performance.
- Internal audit must be objective and impartial; a person should not audit their own work. Where the organization is too small to separate duties internally, use a competent independent auditor.
- Risk acceptance, policy exceptions and release decisions must follow documented authority.
- A missing role owner is an open governance gap, not implied delegation to the founder or engineering team.

## 3. Required roles

| Role | Core responsibilities | Minimum authority / competence |
|---|---|---|
| Founder / Top Management | Approve ISMS scope, policy, objectives, resources, risk appetite, material residual-risk acceptance and management-review actions | Organizational decision authority; understand material security and business risks |
| ISMS Manager | Coordinate ISMS, risk and control registers, evidence, audit, corrective actions, metrics and reporting | Access to relevant records; competence in ISMS coordination and risk management |
| Risk Owners | Assess assigned risks, select treatment, track actions and report residual risk | Authority to coordinate treatment within assigned area |
| Control Owners | Implement, operate, monitor and evidence assigned controls | Operational access and competence for the control |
| Engineering / Product Security Owner | Secure SDLC, application security, tenant isolation, vulnerability handling, release integrity | Technical competence and authority to block unsafe changes |
| IAM Owner | Identity lifecycle, privileged access, authentication and periodic access reviews | Access to identity records and revocation authority |
| Operations / Resilience Owner | Infrastructure configuration, logging, backup, restoration and service continuity | Operational authority and tested recovery competence |
| Incident Lead | Incident triage, coordination, evidence preservation, escalation and post-incident review | Incident command authority and access to response resources |
| Privacy / Legal Owner | Legal applicability, processing roles, privacy notices, rights handling, breach advice and contract review | Appropriate privacy/legal competence; qualified external counsel where required |
| Supplier Owner | Supplier inventory, due diligence, contract obligations, reassessment and exit planning | Authority to obtain supplier evidence and escalate deficiencies |
| People / Workforce Owner | Joiner-mover-leaver processes, training, confidentiality commitments and personnel records | Appropriate HR/people authority |
| Internal Auditor | Independent evaluation of ISMS conformity and effectiveness; reporting findings | Audit competence and independence from audited activities |

## 4. RACI

R = Responsible for doing the work; A = Accountable for the outcome; C = Consulted; I = Informed.

| Activity | Top Mgmt | ISMS Mgr | Control Owner | Privacy/Legal | Internal Auditor |
|---|---|---|---|---|---|
| Approve scope and policy | A | R | C | C | I |
| Maintain risk methodology/register | A | R | R | C | I |
| Approve risk treatment plan | A | R | R | C | I |
| Operate assigned controls | I | C | A/R | C where relevant | I |
| Maintain legal obligations register | A | C | C | R | I |
| Handle privacy rights / breach assessment | I | C | C | A/R | I |
| Approve material risk acceptance | A | R | C | C | I |
| Maintain evidence register | I | A/R | R | C | I |
| Conduct internal audit | I | C | C | C | A/R |
| Approve corrective-action resources | A | R | R | C | I |
| Conduct management review | A/R | R | C | C | I |

A person may hold multiple operational roles in a small organization, but incompatible duties and audit independence must be addressed explicitly.

## 5. Appointment register

| Role | Named person | Deputy | Appointment date | Competence evidence | Delegated authority |
|---|---|---|---|---|---|
| Founder / Top Management | Pending confirmation | Pending | Pending | Pending | Pending |
| ISMS Manager | Unassigned | Pending | Pending | Pending | Pending |
| Engineering / Product Security Owner | Unassigned | Pending | Pending | Pending | Pending |
| IAM Owner | Unassigned | Pending | Pending | Pending | Pending |
| Operations / Resilience Owner | Unassigned | Pending | Pending | Pending | Pending |
| Incident Lead | Unassigned | Pending | Pending | Pending | Pending |
| Privacy / Legal Owner | Unassigned | Pending | Pending | Pending | Pending |
| Supplier Owner | Unassigned | Pending | Pending | Pending | Pending |
| People / Workforce Owner | Unassigned | Pending | Pending | Pending | Pending |
| Internal Auditor | Unassigned | N/A | Pending | Pending | Independent mandate pending |

## 6. Escalation and approval thresholds

The following require documented top-management decision until a formal delegation schedule is approved:
- Acceptance of critical or high residual risks.
- Exceptions affecting customer data, tenant isolation, authentication, encryption, backups or incident reporting.
- Material changes to ISMS scope, security policy or risk appetite.
- Significant supplier exceptions or cross-border data-transfer risks.
- Any decision to proceed with a release while a security hard gate is unmet.

No role defined here authorizes production data mutation, payment execution, secret disclosure, DNS changes or public claims of certification.

## 7. Review

Review appointments and delegated authority at least annually and after organizational change. Update the control register and evidence register when ownership changes.

## 8. Approval

Top management approval: **Pending**  
Effective date: **Not effective until approved**
