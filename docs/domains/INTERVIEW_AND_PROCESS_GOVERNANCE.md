# Interview Operations and Business Process Governance Gap Audit

**Status:** Repository-grounded discovery and requirements baseline. Not a production certification.
**Branch:** `feat/interview-and-process-governance-20261212`
**Rule:** A route, table, document or UI label proves an artifact exists, not that the full workflow is secure, usable, durable or live.

## 1. Interview management — source findings

### Confirmed from source inspection
- `src/pages/Recruitment.tsx` supports job postings, applications, candidate contact details, a `cv_url`, notes and an application status including `interview`.
- The current Recruitment page loads recruitment stages and displays an interview status in the application pipeline.
- `src/pages/HumanResources.tsx` links HR users to recruitment and other People functions.
- `src/pages/Appraisals.tsx` is a separate employee performance review surface.

### Not found in targeted source searches; treat as an implementation gap pending wider verification
- Dedicated interview session/schedule records linked to candidates and job applications.
- Interviewer/panel assignments, calendar invitations and candidate reminders.
- Structured interview templates, competency questions and anchored scoring rubrics.
- Independent interviewer scorecards and panel calibration.
- Interview feedback lifecycle, decision approvals and candidate communication history.
- Consent/notice controls and retention for interview recordings/transcripts.
- Candidate accommodations and consistent assessment variants.
- Candidate-facing AI-use policy and documented assessment-integrity workflow.

Do not assume a candidate status of `interview` means interview scheduling, execution, scoring or decision management exists.

## 2. Interview capability requirements

### Interview lifecycle
1. Configure role outcomes, essential competencies, score anchors and hiring decision rules before candidate assessment.
2. Schedule phone, in-person, video, technical, practical and panel stages; support time zones, availability, rescheduling, reminders and accommodations.
3. Assign interviewers with role permissions, conflict-of-interest declarations and clear responsibilities.
4. Provide standardized question sets, role-specific follow-ups and practical assessment rubrics.
5. Explain the format, note-taking, recording/transcription and AI-use rules to candidates before the interview.
6. Capture interviewer notes and independent scorecards before panel discussion.
7. Compare evidence, resolve disagreements, request another stage if justified and record an authorized human decision.
8. Send candidate communications, preserve a decision trail and apply the retention schedule.

### AI assistance and assessment integrity
- Employers configure each assessment as AI-permitted, AI-restricted or AI-prohibited, with the rules and disclosure visible before the assessment.
- For AI-permitted assessments, evaluate tool selection, prompting, source verification, critical thinking, limitations and the candidate's own contribution.
- For restricted assessments, use consistent role-relevant follow-up questions, practical work samples, live reasoning and explanation of trade-offs.
- An unusual pause, polished response, gaze shift, facial expression, voice pattern or speaking style is not proof of AI use or dishonesty.
- Never infer confidence, honesty, emotion, personality or integrity from facial expressions, eye movements, voice emotion or biometric/behavioral proxies.
- Do not use covert monitoring, automated deception detection or autonomous candidate rejection.
- Record specific job-related evidence, candidate clarification and a human review outcome. Provide reasonable accommodations and an appeal/correction route where appropriate.
- Recording and transcription require clear notice, an applicable lawful basis/consent where required, restricted access, secure storage and retention/deletion controls.

## 3. Wider process and procedure discovery

The repository already has broad module foundations. The priority is to establish complete, connected business lifecycles rather than create duplicate modules. The following is a discovery register: **FOUNDATION / PARTIAL** means a related route, table or documentation was found; **VERIFY** means the complete lifecycle has not been proven; **CANDIDATE GAP** means targeted searches did not find a clear end-to-end implementation. These labels are not production claims.

| Domain | Processes and internal procedures to inventory | Source baseline / evidence still required |
|---|---|---|
| Governance and leadership | Annual/quarterly planning, objectives, delegated authority, board/management decisions, conflict declarations, policy approval, business review, entity changes | Existing planning/intelligence and approvals foundations; verify decision rights, minutes, actions, owner and review closure |
| People and HR | Workforce planning, requisition, recruitment, interview, reference, offer, preboarding, onboarding, probation, attendance, shifts, leave, payroll, appraisal, learning, promotion, grievance, discipline, accommodation, transfer, exit and access removal | Recruitment, People, appraisals, HR, leave, attendance, payroll, contracts, benefits and training surfaces found; verify complete handoffs and secure employee lifecycle |
| Finance | Budget creation/revision, purchase authority, invoice issuance, collections, credit notes, refunds, expense claims, payment approvals, reconciliation, month-end close, tax evidence, payroll controls and fraud escalation | Broad finance/accounting/payroll artifacts exist; verify end-to-end accounting integrity, approvals, reversals, reconciliations and jurisdictional handling |
| Procurement and vendors | Purchase request, budget check, sourcing, RFQ, quote comparison, vendor due diligence, conflict check, purchase order, receipt, invoice match, payment, supplier review and termination | Vendors, RFQs, purchase orders, procurement and requisition foundations found; verify three-way match, authority, vendor changes and exception controls |
| Sales and customers | Lead capture, qualification, proposal, pricing exception, contract, handover, customer onboarding, delivery, renewal, complaint, refund, churn and data request | CRM, quotes, signatures, portal and support foundations found; verify full handoff, service commitments, complaint resolution and renewal controls |
| Service and operations | Service request, work planning, scheduling, job dispatch, quality check, customer acceptance, rework, incident, escalation, subcontractor control and closure | Tasks, projects, operations and tickets exist; verify scheduling, service levels, work evidence, acceptance and exception handling |
| Inventory and assets | Item setup, receiving, inspection, put-away, transfer, count, adjustment, reservation, issue, return, maintenance, loss, disposal and asset assignment/return | Inventory, stock movement, procurement and asset artifacts found; verify custody, approval, reconciliation and audit trail |
| IT and security | Joiner/mover/leaver access, privileged access, MFA, device issue/return, access review, secrets, vulnerability handling, backup, restore, incident response, vendor access and secure disposal | Security, SSO/API, privacy and operational docs found; verify access certification, incident exercises, restore drills and evidence |
| Legal, privacy and records | Contract review, signature authority, retention, legal hold, privacy request, consent/preference, breach assessment, data sharing, records classification and secure disposal | Legal/signature/privacy/retention foundations found; verify region-specific notices, lawful basis, request fulfilment and actual deletion controls |
| Quality and compliance | Control register, risk assessment, policy attestation, training, inspection, nonconformance, corrective/preventive action, audit plan, findings, evidence and re-test | Some governance, audit and event foundations exist; verify control owners, testing cadence, findings closure and evidence lineage |
| Business continuity | Critical process inventory, dependency map, outage response, alternate work, supplier disruption, communications, recovery priorities, RPO/RTO and restore exercise | Recovery/continuity gaps are explicitly raised in readiness documents; verify tested recovery, not just written plans |
| Product and change management | Change request, impact/risk review, approval, test plan, release, rollback, customer communication, incident follow-up and post-implementation review | Release and deployment processes documented; verify operational change approval, rollback rehearsal and customer impact tracking |
| Knowledge and internal communications | Document creation, review, approval, publication, acknowledgment, version retirement, announcements, handover, meeting decisions and internal escalation | Knowledge, announcements and collaboration surfaces exist; verify controlled document lifecycle and acknowledged policy versions |

## 4. Internal procedures every business should be able to configure

These are recommended control patterns, not universal legal requirements. Each business can enable only the procedures appropriate to its size, sector and jurisdiction.

### Authority and separation of duties
- Delegation of authority and approval limits.
- Maker-checker review for sensitive financial and administrative actions.
- Conflict-of-interest disclosure and recusal.
- Emergency override with reason, expiry and retrospective review.
- Role changes and periodic access recertification.

### People and workplace
- Recruitment and fair selection.
- Reference and credential checks.
- Employee onboarding, role changes and exit.
- Performance and development reviews.
- Attendance, leave, overtime and shift changes.
- Workplace conduct, grievance, discipline and whistleblowing.
- Health, safety, incident and emergency response.
- Equipment custody and return.

### Money, purchasing and property
- Budget ownership and variance approval.
- Vendor onboarding and bank-detail change verification.
- Purchase requests, quote comparisons and purchase orders.
- Goods receipt and invoice matching.
- Expense reimbursement and corporate card reconciliation.
- Cash handling, refunds, write-offs and credit notes.
- Stock counts, adjustments, losses and asset disposal.

### Customer and service quality
- Customer identity and account changes.
- Contract/scope approval and handover.
- Complaint acknowledgement, investigation and resolution.
- Service outage and missed commitment escalation.
- Refund/credit approval and customer data requests.
- Quality inspection, acceptance and rework.

### Information, technology and continuity
- Data classification and permitted sharing.
- File upload, scanning, access and retention.
- Password/MFA and privileged access.
- Joiner/mover/leaver access removal.
- Security incident reporting and response.
- Backup, restore and disaster recovery.
- Vendor/integration access and offboarding.
- Business continuity and emergency communication.

## 5. Standard process record

Every process in Avenize should have:
- Process ID, name, domain, purpose, scope and trigger.
- Accountable owner, responsible roles, consulted parties and approver.
- Inputs, prerequisites, systems and data classification.
- Steps, decision points, handoffs, service expectations and outputs.
- Normal path, exceptions, escalation and recovery.
- Required approvals and segregation-of-duties controls.
- Evidence/records created, retention rule and access permissions.
- Policy/SOP/work-instruction links and version.
- Risks, control objectives, test method and review frequency.
- Metrics, baseline, service target and owner.
- Status: proposed, mapped, drafted, in review, approved, published, monitored, needs revision, retired.
- Last tested date, test result, unresolved findings and corrective actions.

## 6. Process discovery method

1. Start with business outcomes and customer/employee journeys, not the current menu structure.
2. Interview owners and frontline staff; observe real work and inspect forms, spreadsheets, chats, email handoffs and exceptions.
3. Draw the as-is flow including wait states, duplicate entry, manual reconciliation, rework and single-person dependencies.
4. Identify risks and controls: what can go wrong, what prevents it, what detects it and how recovery happens.
5. Decide whether a policy, procedure, SOP, work instruction, checklist, form, approval, training or automation is required.
6. Design the to-be workflow and identify the canonical Avenize module/entity that should own each record.
7. Pilot with real users and test normal, denied, exception, reversal, outage and handover paths.
8. Measure adoption, cycle time, error/rework, control failures and customer/employee outcomes.
9. Approve, publish, train, acknowledge and schedule the next review.
10. Re-audit quarterly or after material process, legal, security or organizational change.

## 7. Prioritization

**P0 — safety, security, financial integrity and legal exposure**
- Privileged access and joiner/mover/leaver controls.
- Payment, vendor bank-detail and approval separation.
- Security/privacy incident handling and recovery.
- Employee safety, harassment/grievance escalation and sensitive case access.
- Record retention, legal hold and secure disposal.
- Release/change approval and rollback evidence.

**P1 — core operating reliability**
- Complete recruitment/interview/offer/onboarding lifecycle.
- Customer complaint and service recovery.
- Procurement-to-payment and receiving-to-stock reconciliation.
- Month-end close and financial exception handling.
- Document/policy approval, versioning, acknowledgment and training.
- Scheduling, workload handoffs and escalation.
- Quality checks, nonconformance and corrective action.

**P2 — scale and optimization**
- Skills/capacity planning, succession and cross-training.
- Supplier/customer performance reviews.
- Advanced process mining and automation opportunity discovery.
- Continuous improvement and benchmarked service levels.

Priorities must be re-scored against the actual industry, country, team size and risk exposure.

## 8. Acceptance criteria for Avenize Process Governance

- One tenant-scoped process register; no duplicate task, document, approval or audit system.
- Reusable templates can instantiate assigned work in Tasks/Projects/Automations.
- Policies are version-controlled; acknowledgments point to the exact version.
- Approval limits, maker-checker rules and role permissions are enforced server-side.
- Every exception, override and material decision has an actor, timestamp, reason and audit trail.
- Owners can see overdue reviews, untested controls, unresolved findings and policy acknowledgments.
- Process maps and procedures are mobile-readable and usable by non-technical staff.
- AI suggestions cite source records, label assumptions and require human approval for consequential changes.
- Tests cover tenant isolation, unauthorized access, stale versions, approval bypass, failed handoffs, duplicate execution, retention and recovery.
- A feature is marked complete only after a representative user can perform the full workflow and evidence is captured.

## 9. Delivery order

1. Publish the process register and governance requirements; identify owners and risk.
2. Finish interview scheduling, question guides, independent scorecards and panel decisions.
3. Add transparent AI-use assessment policy and candidate communication.
4. Build policy/SOP lifecycle using the existing Knowledge system.
5. Connect approved process templates to Tasks, approvals, notifications and evidence.
6. Close P0 internal control gaps before expanding advanced process mining.
7. Validate by industry-specific walkthroughs and production evidence.

## 10. Evidence references inspected

- `src/pages/Recruitment.tsx` — recruitment postings, applications, CV URL, application status and stages.
- `src/pages/HumanResources.tsx` — HR overview and employee/leave/attendance/payroll/appraisal/recruitment/contracts/benefits/training tabs.
- `src/pages/Appraisals.tsx` — employee performance review UI.
- `docs/OPERATIONAL_BACKBONE_ANALYSIS.md` — previously identified organization, approval-chain, routing, escalation and operational-backbone gaps.
- `docs/REPO_CAPABILITY_CONSOLIDATION_PLAN.md` — instruction to verify existing capabilities and add only gaps confirmed by the evidence ledger.
- `docs/IN_APP_CAPABILITY_GAP_LEDGER.md` — source-evidence status vocabulary and end-to-end verification rule.
- `docs/BUSINESS_OWNER_PRODUCT_GAP_AUDIT.md` — cross-cutting recovery, security, onboarding, offline, integration and lifecycle risks.
- `MASTER_CLOSURE_CHECKLIST.md` — distinction between repository, CI and production evidence.

Older documents contain dated or conflicting status snapshots. Reconcile them with current main, live schema, RLS, actual user journeys and production before changing data models or calling a capability missing/complete.
