# People Lifecycle: Recruitment, Verification, Onboarding and Workplace Standards

## Purpose

Connect candidate evaluation, reference verification, employee onboarding, policies and procedures, learning, performance and offboarding into one auditable People lifecycle. Reuse the existing People, Recruitment, Knowledge, Tasks, Training, Appraisals, Security and Automations capabilities; do not create a second HR or document system.

## Current repository baseline (code inspection)

- `src/pages/Recruitment.tsx` already manages job postings, applications, pipeline status, applicant contact details, notes, and a `cv_url` link.
- The current recruitment UI does not parse CV contents, create a structured job-related scorecard, or manage referee records and verification outcomes.
- `src/pages/People.tsx` already supports team membership, invitations, role assignments, pending-invite management, staff deactivation/reactivation and offboarding with successor responsibility transfer.
- `src/pages/Onboarding.tsx` and `docs/domains/ONBOARDING.md` describe account/workspace onboarding and invite acceptance. That is not a complete new-employee company onboarding journey.
- Existing HR surfaces include recruitment, appraisals, contracts, benefits and training. Existing knowledge pages can hold company policies and procedures, but a controlled policy lifecycle (owner, approval, version, acknowledgment, review and retirement) needs verification and extension.
- Existing tables include `job_applications`, `job_postings`, `staff_contracts`, `staff_documents` and `training_records`. Do not assume that a table or a UI field proves a complete workflow is live or correctly secured.

## Capability 1 — CV and resume review

### Required workflow
1. Securely receive supported CV files and associate them with a candidate/application.
2. Extract candidate-stated facts with source-page/section references: roles, dates, responsibilities, skills, qualifications and certifications.
3. Compare evidence against a role-specific rubric defined before candidate review.
4. Produce a structured scorecard with evidence, missing information and follow-up questions.
5. Keep AI-generated extraction and matching visibly labelled as assistance, not verified fact.
6. Require a human reviewer to record the decision and rationale.

### Safeguards
- No autonomous rejection or ranking based on protected characteristics or proxies.
- Do not infer age, ethnicity, religion, health, disability, gender, personality or other sensitive traits.
- Ignore photograph, name and demographic cues for scoring.
- Apply candidate notice, lawful processing basis, least-privilege access, secure storage, retention and deletion controls.
- Give candidates a route to correct inaccurate information where applicable.

## Capability 2 — New employee company onboarding

This is separate from account signup and invited-user workspace activation.

### Required workflow
- Pre-boarding: accepted offer, contract, start date, manager, equipment, authorized checks and required documents.
- First day: welcome, introductions, access provisioning, role expectations and safety essentials.
- First week: policies, SOPs, tools, communication, training and responsibility handoffs.
- 30/60/90-day milestones: manager check-ins, objectives, training completion, employee feedback and support actions.
- Probation/confirmation: decision against contract and applicable local requirements, with documented human review.
- Connect checklist items to Tasks, Calendar, Training, Knowledge, Security and approved access workflows.

### Safeguards
- Access is least-privilege and approved by authorized owners.
- Never collect or store passwords, MFA recovery codes or secrets in onboarding checklists.
- Country- and contract-specific employment requirements must be configurable; no universal probation or document rule.

## Capability 3 — Company policies, procedures and protocols

Use Knowledge as the canonical document store, with a controlled lifecycle.

Every controlled document should support:
- Type: policy, SOP, procedure, work instruction, protocol or guidance.
- Owner, audience, scope, identifier and version.
- Draft, review, approved, published, superseded and retired states.
- Reviewer/approver identity, timestamps and decision history.
- Effective date, next review date and change reason.
- Role/team publication, acknowledgment and linked training.
- Exception handling, incident escalation and audit history.

Only approved versions are presented as current policy. Preserve prior versions and acknowledgments; do not silently overwrite history.

## Capability 4 — Reference management and verification

### Reference register
Associate one or more referees with a candidate and later the employee record where appropriate. Capture name, organization, position, relationship, contact details, source of details, preferred contact method, authorization/notice record, request dates, reminders, response and reviewer.

### Verification workflow
- Obtain and record candidate authorization or another applicable lawful basis before checks.
- Independently validate referee contact details through an official channel where practical.
- Record what was requested, sent, received and independently verified.
- Distinguish verified, partially verified, pending, unable to verify, disputed and declined/no response.
- Record discrepancies, clarification attempts, candidate response, evidence source, reviewer and decision.
- Never treat no response as a negative reference or an unverified statement as established fact.

## Shared architecture and acceptance criteria

- Tenant isolation is enforced in database policies/RPCs, not merely by frontend filters.
- Sensitive candidate and employee documents use private storage and short-lived authorized access; no public CV URLs.
- Every read/write follows role permissions and audit logging.
- Candidate records are linked to hired staff without losing recruitment history or creating duplicate identities.
- Employee onboarding checklists are reusable templates, instantiated per hire, with owners, due dates, status and evidence.
- Policies and acknowledgments are version-bound so a new revision does not rewrite old acknowledgments.
- Reference checks and CV review records are access-restricted and retention-controlled.
- AI assistance must expose source evidence, uncertainty and human decision points.
- Test cross-tenant isolation, unauthorized access, file access expiry, retention/deletion, candidate correction, audit history and mobile workflows.
- No production migration, policy change, document ingestion or external reference contact occurs without its own review and approval.

## Delivery order

1. Reuse current recruitment records; add secure CV upload and structured human-reviewed scorecards.
2. Add reference register and auditable reference request/response workflow.
3. Add reusable employee onboarding templates and per-hire checklists.
4. Add controlled policy/SOP lifecycle using Knowledge.
5. Connect training, appraisals, access provisioning, automations and offboarding.
6. Add optional AI extraction and summaries only after privacy, storage, evaluation and human-review controls are tested.

## Starter playbooks

The Knowledge library includes copy-ready guides for CV review, new employee onboarding, policy/SOP management and reference verification. These are implementation guides, not evidence that the underlying transactional workflows are already implemented.
