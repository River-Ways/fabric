# Avenize ISMS Risk Assessment and Treatment Register

**Programme:** Global ISMS / SOC 2 / privacy assurance  
**Baseline:** `main` at `ee853666ec98fde08273db0f83dad35f6829b227` (2026-12-26)  
**Working branch:** `compliance/global-assurance-foundation-20261226`  
**Status:** Initial risk assessment register populated from documented repository/CI leads. Scores are provisional prioritization estimates, not measured probabilities or approved risk acceptance. Reassess against the current candidate SHA, actual architecture, threat model and business impact.

## 1. Purpose and decision rules

This register records risks to the confidentiality, integrity, availability, privacy and lawful operation of Avenize and its customers' information. It supports ISO/IEC 27001 clauses 6.1.2 and 6.1.3 and provides risk inputs to SOC 2 control design. It is not a substitute for the full risk assessment, Statement of Applicability, DPIAs, legal advice or auditor evaluation.

Risk assessment must be performed for the defined ISMS scope and consider:
- Assets, data subjects, customers, business services and dependencies.
- Threat sources/events, vulnerabilities, existing controls and plausible attack paths.
- Confidentiality, integrity, availability, privacy, legal/regulatory, financial, contractual and reputational consequences.
- Inherent risk before controls and residual risk after verified controls.
- Risk owner, treatment owner, target date, treatment option and evidence of effectiveness.

Do not reduce a score merely because a control is documented or implemented. A control receives risk-reduction credit only when its design and operation have been evidenced for the relevant scope and period.

## 2. Scoring method

### Likelihood (L)

| Score | Description |
|---|---|
| 1 — Rare | Exceptional circumstances; no credible routine path identified |
| 2 — Unlikely | Plausible but requires unusual conditions or multiple independent failures |
| 3 — Possible | Credible path exists; could occur under normal operating conditions |
| 4 — Likely | Known exposure, repeated precursor activity or weak controls make occurrence expected |
| 5 — Almost certain | Active exploitation, repeated occurrence or control failure makes occurrence imminent/ongoing |

### Impact (I)

Score the highest credible impact across confidentiality, integrity, availability, privacy, legal/regulatory, financial, contractual and reputation dimensions.

| Score | Description |
|---|---|
| 1 — Insignificant | Negligible disruption or limited internal rework; no meaningful customer/data impact |
| 2 — Minor | Localized and readily reversible impact; limited affected users; low recovery effort |
| 3 — Moderate | Material service degradation or limited customer/data impact; reportable/contractual implications possible |
| 4 — Major | Significant customer/tenant exposure, prolonged outage, material financial/legal impact or broad remediation |
| 5 — Severe | Systemic cross-tenant compromise, catastrophic data loss, major unlawful processing, existential business impact or severe regulatory consequences |

### Rating

`Risk score = Likelihood × Impact`

| Score | Rating | Required handling |
|---|---|---|
| 1–4 | LOW | Owner-managed; record rationale and monitor |
| 5–9 | MODERATE | Treatment decision and review at least quarterly |
| 10–16 | HIGH | Prioritized treatment plan, accountable owner and target date; leadership visibility |
| 17–25 | CRITICAL | Immediate escalation; contain exposure where safe; no launch/release relying on the affected control until authorized risk decision |

These bands are a programme working scale. The ISMS owner must validate thresholds against Avenize's context and approve them. Legal duties, customer commitments, security policy and safety constraints override a low numerical score.

## 3. Treatment and acceptance

For each risk select one or more:
- **Modify:** implement or improve controls to reduce likelihood/impact.
- **Avoid:** stop the activity or remove the exposure.
- **Share:** transfer a defined portion through contract/insurance without assuming legal accountability disappears.
- **Retain:** consciously accept residual risk within delegated authority, with documented rationale, owner, expiry and monitoring.

No risk is accepted by silence, missing owner, a closed ticket, or an unreviewed exception. Critical and high residual risks require explicit approval by the designated executive risk authority; any legal or privacy risk requiring counsel must have counsel's written advice attached. A risk owner cannot independently approve their own exception where segregation is required. Acceptance does not override statutory obligations, contractual commitments, customer safety, or certification-body requirements.

## 4. Initial risk register

All ratings below are provisional inherent-risk estimates based on the inherited 2026-12-26 programme snapshot. Residual risk is **NOT ASSESSED** until controls are tested. Owners are role placeholders and must be assigned to actual people by management; no individual assignment is implied.

| Risk ID | Risk statement / affected asset | Initial L | Initial I | Score / rating | Existing control evidence | Treatment / required evidence | Accountable role | Target | Residual |
|---|---|---:|---:|---|---|---|---|---|---|
| RSK-IAM-001 | A flaw in tenant-scoped authorization, RLS, RPC, storage, exports, search or admin paths could expose one business's data to another tenant | 4 | 5 | 20 CRITICAL | Tenant isolation is marked IMPLEMENTED — UNVERIFIED; prior launch audit warned complete adversarial proof was missing | Inventory all tenant data paths; two-tenant synthetic allow/deny matrix; test DB/RPC/storage/Edge/API/search/export/admin; fix every bypass; preserve exact-SHA test results | Security / Engineering owner | Immediate; before external traffic relying on isolation | NOT ASSESSED |
| RSK-IAM-002 | Account takeover or unauthorized access could result from weak authentication, recovery, session lifecycle, MFA or abuse throttling | 4 | 5 | 20 CRITICAL | IAM controls unverified; prior audit warned auth abuse throttling and bot mitigation gaps | Verify MFA for workforce/privileged accounts; auth and recovery abuse tests; rate limits/bot controls; session revocation; alerts; test lockout and recovery safely | Security / Identity owner | Immediate | NOT ASSESSED |
| RSK-SDLC-001 | Untriaged source-security findings may contain exploitable weaknesses in application code | 4 | 4 | 16 HIGH | Initial Semgrep report: 79 blocking findings across 1,538 tracked files; raw finding dispositions not established in this register | Retrieve raw artifact; triage all findings; classify false positives with rationale; fix confirmed issues; rerun on exact SHA and retain artifact | AppSec / Engineering owner | Before release candidate | NOT ASSESSED |
| RSK-SDLC-002 | Vulnerable production dependencies may enable compromise or denial of service | 4 | 4 | 16 HIGH | Initial dependency audit reported three high-severity findings involving DOMPurify 3.4.16 and React Router/DOM 7.18.4; current status unknown | Re-run audit against current lockfile; patch supported versions; test compatibility; generate SBOM and archive audit output | Dependency / Engineering owner | Before release candidate | NOT ASSESSED |
| RSK-SDLC-003 | Weak input validation, field tampering or mass assignment could allow unauthorized state changes | 3 | 5 | 15 HIGH | Prior 20-point audit warned on per-route validation and field-tampering coverage | Inventory API/action routes; define schemas and server-side authorization; negative tests for forbidden fields, ownership changes, privilege escalation and malformed input | API / Engineering owner | Before release candidate | NOT ASSESSED |
| RSK-SDLC-004 | Uncontrolled or unreproducible release changes could introduce defects or prevent reliable rollback | 3 | 4 | 12 HIGH | Initial operationalization workflow generated 11 tracked-file changes and failed because generated changes were uncommitted | Fix deterministic generation; require clean-tree checks, protected review, immutable artifact/SHA provenance and tested rollback; rerun workflows | Release Engineering owner | Before release candidate | NOT ASSESSED |
| RSK-PRIV-001 | Failure to fulfill data-subject rights may cause unlawful retention/disclosure and regulatory or customer harm | 3 | 5 | 15 HIGH | Privacy-rights fulfilment marked GAP in initial control register | Map request intake, identity verification, access/correction/export/erasure/objection, exceptions, processor propagation and backup expiry; execute synthetic end-to-end tests | Privacy owner | Before processing at scale / applicable market launch | NOT ASSESSED |
| RSK-PRIV-002 | Consent or preference enforcement may permit non-essential tracking after rejection or withdrawal | 3 | 4 | 12 HIGH | Consent implementation marked IMPLEMENTED — UNVERIFIED; runtime reject/granular/withdraw/network tests outstanding | Browser/network tests by production origin and relevant region; verify tags, pixels, storage and vendor state; test reject, withdrawal, reload and race conditions | Privacy / Web Engineering owner | Before ads or tracking launch | NOT ASSESSED |
| RSK-PRIV-003 | Incorrect controller/processor roles, lawful bases, notices or transfer mechanisms could make processing non-compliant | 3 | 5 | 15 HIGH | Jurisdiction and role analysis requires actual data flows and qualified counsel | Complete data inventory/ROPA where required; map purposes, roles, locations, vendors and transfers; counsel approves lawful basis, notices, DPA and transfer safeguards | Privacy lead + external counsel | Before relevant processing/market entry | NOT ASSESSED |
| RSK-DATA-001 | Undefined retention and disposal may leave personal/customer data accessible beyond its purpose | 3 | 4 | 12 HIGH | DATA-03 marked GAP | Approve category/purpose schedule; implement deletion and legal holds; test primary, object, log, vendor and backup lifecycle; retain redacted evidence | Data Protection / Engineering owner | Prioritized | NOT ASSESSED |
| RSK-VND-001 | An insecure or poorly governed supplier/subprocessor may expose data or disrupt critical services | 3 | 4 | 12 HIGH | VND-01 marked GAP; complete supplier inventory not evidenced | Inventory vendors, data, purpose, regions, subprocessors, contracts/DPA, security reports, incidents, deletion and transfer terms; tier and review | Vendor / Procurement owner | Before new vendor data access | NOT ASSESSED |
| RSK-IR-001 | A security incident may be detected late or handled inconsistently, increasing harm and missing notification duties | 3 | 5 | 15 HIGH | Incident plan, tabletop and jurisdictional playbook evidence not established | Assign incident command/deputy; approve response plan and evidence preservation; conduct tabletop; counsel validates notification decision trees and deadlines | Security / Incident Response owner | Before production scale | NOT ASSESSED |
| RSK-BCP-001 | Backup failure or untested recovery may cause prolonged outage or irreversible customer-data loss | 3 | 5 | 15 HIGH | Backup/restore, BIA, RPO/RTO evidence not established | Inventory backups and dependencies; confirm encryption/access/retention; define business-approved RPO/RTO; execute isolated restore and recovery exercise | Reliability / Engineering owner | Before production scale | NOT ASSESSED |
| RSK-GOV-001 | Unclear ISMS scope, ownership, policy approval or management review may make controls inconsistent and audit evidence unreliable | 3 | 4 | 12 HIGH | Governance controls GOV-01–04 NOT STARTED | Approve ISMS scope, context, policy, objectives, roles, risk methodology, internal audit plan and management review cadence; preserve signed approvals | Executive sponsor / ISMS owner | Foundation gate | NOT ASSESSED |
| RSK-ADS-001 | Advertising before consent, privacy, identity, security and support gates pass may expose users and Avenize to regulatory, reputational and operational harm | 3 | 5 | 15 HIGH | Ads launch gates documented; current completion not established | Maintain launch kill-switch and gate checklist; verify each hard gate on exact release SHA; obtain founder market/platform/claim approval | Growth owner + Security + Privacy | Before paid acquisition | NOT ASSESSED |

## 5. Immediate treatment priorities

1. **Contain critical identity and tenant risks.** No external launch decision should rely on unverified tenant isolation or identity-abuse controls.
2. **Refresh vulnerability evidence.** The historical Semgrep/dependency results are leads, not current findings; retrieve current reports and close every confirmed high/critical issue with retest evidence.
3. **Close privacy enforcement gaps before tracking/ads.** Reject-all and withdrawal must be demonstrated in browser/network evidence, not inferred from UI state.
4. **Establish operational resilience.** Backup restore, incident tabletop and escalation ownership must be exercised and recorded.
5. **Establish governance.** Approve ISMS boundary, owners, objectives, risk methodology and review authority.

## 6. Risk review and change triggers

- Review critical risks at least weekly while open; high risks at least monthly; all risks at least quarterly.
- Reassess after material code, architecture, hosting, vendor, data-flow, market, legal or threat changes and after incidents or failed tests.
- Record reviewer, meeting/decision ID, changed scores, evidence, acceptance expiry and treatment progress.
- Escalate overdue critical/high treatment items to the executive sponsor.
- Preserve superseded ratings and decisions; never overwrite history without an audit trail.

## 7. Required approvals and unresolved inputs

The following cannot be inferred from source code and require management confirmation:
- Actual executive sponsor, ISMS owner, security owner, privacy owner, incident commander and deputies.
- Approved risk appetite, rating thresholds and risk acceptance delegation.
- ISMS scope, contracting entity, locations, workforce and service boundaries.
- Customer/data-subject profile, service commitments, impact tolerances and business-approved RPO/RTO.
- Vendor inventory, hosting/support locations and data-transfer facts.
- Market-entry order and any regulated customer segments.

Qualified counsel must validate legal interpretations, applicability, breach obligations, transfer mechanisms and contractual terms. An external assessor must independently determine assurance scope and sufficiency.

## 8. Relationship to other programme artefacts

- Control objectives: `UNIFIED-CONTROL-REGISTER.md`
- Evidence intake and provenance: `EVIDENCE-REGISTER.md`
- Global legal applicability: `GLOBAL-JURISDICTION-REGISTER.md`
- Programme and stage gates: `GLOBAL-ASSURANCE-ROADMAP.md`

This register is an internal working artefact. It is not an ISO certificate, SOC 2 report, AICPA opinion, legal opinion, or declaration of compliance.
