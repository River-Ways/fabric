# Avenize external repository adoption register

**Status:** proposal and engineering intake baseline — not yet adopted into production  
**Target:** Avenize Business OS (`akinsify00511-cpu/fabric`)  
**Hosting constraint:** Cloudflare Workers + Static Assets remains authoritative  
**Change policy:** isolated branches and draft PRs only; no merge, production write, migration, deployment, billing change, or live payment action.

## Decision rules

1. Prefer a focused capability or development-time skill over importing a second full business application.
2. Do not copy or vendor source code until the exact upstream commit, license, notices, transitive dependencies, and commercial-use implications are reviewed.
3. Pin every adopted repository/skill to an immutable commit SHA. A branch name or a README is not a version pin.
4. Treat prompts, skills, MCP servers, hooks, scripts, containers, and agent instructions as untrusted code. Review permissions, network access, secret handling, shell execution, and supply-chain provenance before running.
5. No third-party service may receive Avenize customer data, credentials, payment data, payroll/PII, or production database access without a separate data-protection and security approval.
6. All integrations must preserve tenant isolation, least privilege, auditability, idempotency, rate limits, and existing Avenize authorization boundaries.
7. Prefer API/webhook integration or native implementation over embedding a whole competing product. Keep Cloudflare deployment compatibility.
8. An item is not “adopted” until its acceptance tests pass and an independent reviewer signs off.

## Adoption register

| Priority | Candidate | Avenize fit | Adoption decision | License / risk gate | Acceptance evidence |
|---|---|---|---|---|---|
| P0 | [PentAGI](https://github.com/vxcontrol/pentagi) | Security / release assurance | Use as an isolated, authorized staging security-assessment harness; do not connect it to production or give it unrestricted credentials. | Verify exact commit, component licenses, container images, model/provider terms, outbound network controls and secret isolation. | Reproducible staging run; scope allowlist; findings mapped to Avenize issues; no production access; independently triaged and retested findings. |
| P0 | [Graphify](https://github.com/Graphify-Labs/graphify) | Engineering navigation / codebase understanding | Evaluate as a developer-only code graph to accelerate impact analysis across routes, services, SQL migrations and edge functions. | Pin commit; inspect parser/indexing behavior, telemetry and data retention. Keep private source and generated graph local/private. | Indexes a clean checkout; useful symbol/call/dependency queries; no source upload; stale-index detection; measured query usefulness. |
| P0 | [Matt Pocock skills](https://github.com/mattpocock/skills) | TypeScript / React engineering | Curate specific skills into the developer workflow; do not install the whole collection blindly. | Confirm exact upstream repository and license; review skill instructions and executable hooks individually. | Selected skills have pinned SHA, local review record and examples; typecheck/tests/build unchanged or improved. |
| P0 | [Ponytail](https://github.com/DietrichGebert/ponytail) | Agentic engineering workflow | Evaluate as a constrained coding-agent workflow; adopt only useful planning/review conventions. | Verify upstream identity, license, dependencies, shell/network permissions and prompt injection boundaries. | Sandbox-only execution; no unapproved write/deploy actions; patch quality and test evidence recorded. |
| P0 | [RTK](https://github.com/rtk-ai/rtk) | Developer tooling / token-efficient CLI | Candidate only; verify repository identity and current project purpose before installation. | Identity and license are unconfirmed in this register. No install until verified. | Verified upstream URL, immutable SHA, license and isolated CLI test. |
| P0 | [Emil Kowalski skills](https://github.com/emilkowalski/skills) | UI motion / interaction quality | Curate motion and interaction guidance for Avenize's premium interface; apply to existing components, not a wholesale redesign. | Verify license and exact skill content; inspect any scripts/hooks. Respect reduced-motion and accessibility. | Motion review checklist; reduced-motion behavior; keyboard/accessibility checks; performance budget. |
| P1 | [Chatwoot](https://github.com/chatwoot/chatwoot) | CRM / Tickets / customer portal | Strongest product integration candidate: connect an external customer-support inbox to Avenize CRM via API/webhooks; initially no embedded fork. | Core and enterprise licensing differ; verify exact edition/license, deployment requirements, data residency, webhook signing, API scopes and maintenance burden. | Tenant-safe contact/conversation mapping; signed webhook verification; idempotency; audit log; opt-in data sync; end-to-end sandbox test. |
| P1 | [OpenSEO](https://github.com/every-app/open-seo) | Marketing / growth intelligence | Evaluate as an internal SEO research workflow and MCP integration; no automatic publishing or customer-data access. | Verify license and provider terms; DataForSEO/API usage may incur costs. No keys or paid usage without approval. | Mock-provider test; source attribution; quota/cost guardrails; reproducible keyword/technical audit; no publish side effects. |
| P1 | [AppFlowy](https://github.com/AppFlowy-IO/AppFlowy) | Knowledge Base / docs | Use UX and information-architecture patterns as reference; prefer Avenize-native docs/knowledge capabilities over embedding the full app. | AGPL-3.0: no source reuse or network-service incorporation without legal review of obligations. | Written design-only/reuse decision; native Avenize acceptance tests for docs, permissions, search and tenant isolation. |
| P1 | [OpenProject](https://github.com/opf/openproject) | Projects / portfolio planning | Study dependency, milestone, Gantt and portfolio workflows; implement only missing native capabilities. | GPL-3.0: reference-only unless legal review approves code reuse and distribution implications. | Product gap mapped to current Avenize Projects; native workflow prototype; permissions and date/dependency tests. |
| P2 | [OpenWhispr](https://github.com/OpenWhispr/openwhispr) | Desktop companion / dictation | Evaluate as an optional desktop companion or inspiration for voice input; not a required Avenize web-app dependency. | Verify MIT license at pinned SHA, model/API terms, local audio retention and permission prompts. | Local-only transcription test; explicit recording consent; no audio retention by default; redaction and deletion test. |
| P2 | [VoiceStudio](https://github.com/debpalash/VoiceStudio) | Marketing / training / multilingual audio | Research voiceover, dubbing and transcription workflows; keep separate from core app until a specific customer use case is validated. | AGPL-3.0 and model-weight/provider licenses require review; voice likeness/consent and data-processing controls required. | Rights/consent checklist; test corpus with licensed voices; language quality review; cost and retention controls. |
| P2 | [Cap](https://github.com/CapSoftware/Cap) | Onboarding / support / product demos | Evaluate short product walkthrough capture for onboarding and support; do not embed a fork initially. | Most application code is AGPLv3 with component exceptions; verify per-package license and distribution obligations. | Recording consent; redaction of secrets/PII; secure sharing; retention controls; usable Avenize walkthrough pilot. |
| P2 | [UI UX Pro Max](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill) | Design system / product UI | Use as a design-review skill for layout, responsive behavior, hierarchy and visual consistency. | Verify exact source/license; treat generated recommendations as suggestions, not authority over Avenize design constitution. | Apply to one bounded screen; compare against existing design tokens; accessibility and responsive checks pass. |
| P2 | [Humanizer](https://github.com/blader/humanizer) | Marketing / product copy | Use as an editorial checklist for natural, specific copy; never as a substitute for factual review. | Verify exact repo/license and inspect prompt instructions. No customer content sent to external services. | Copy review against factual claims, brand voice, localization and legal/SEO constraints. |
| P2 | [Corey Haines marketing skills](https://github.com/coreyhaines31/marketingskills) | Growth / acquisition | Curate selected research, positioning, landing-page and conversion skills for marketing experiments. | Verify upstream license and each skill's external-service assumptions. No unapproved ad spend or campaign sends. | One experiment brief with hypothesis, audience, baseline, metric and stop condition; no live send/spend without approval. |
| P3 | [Open Higgsfield](https://github.com/wide-trace/open-higgsfield) | Creative / campaign assets | Experimental research only; do not make it a production dependency. | Maturity and license need verification; check upstream provider terms, generated-asset rights, secrets and remote execution. | Verify repository activity, license and provenance; generate only non-sensitive test assets; human rights/brand review. |
| P3 | [Cal.diy](https://github.com/calcom/cal.diy) | Scheduling / Calendar | Research UX only; do not use as a commercial production scheduler without resolving upstream's stated usage limitations. | Verify current README, license, Cal.com product/enterprise terms and calendar provider permissions. | Native Avenize calendar requirements mapped; OAuth scopes and tenant isolation tested; production-use rights confirmed. |
| HOLD | Lemo-Opuscar | Unknown | No action until the exact repository URL and intended capability are supplied. | Identity, source, license and security posture unknown. | Exact upstream URL, owner, license, commit and use case verified. |

## Work packages and order

### WP-01 — Developer acceleration (P0)
- Build a curated, pinned skill set from Graphify, Matt Pocock, Ponytail, Emil Kowalski and verified RTK.
- Keep tools in a developer-only sandbox. Do not grant production secrets, repository administration, deployment, billing or merge permissions.
- Add a repeatable adoption manifest recording upstream URL, commit SHA, license, files imported, review date and test result.
- Measure time-to-impact-analysis and patch review quality against a baseline.

### WP-02 — Security validation (P0)
- Assess PentAGI in a disposable, explicitly scoped staging environment.
- Convert each validated finding into a tracked remediation with owner, severity, reproduction, fix, regression test and independent retest.
- Exclude production systems and customer data. No exploit execution outside the approved staging scope.

### WP-03 — CRM customer communications (P1)
- Prototype Chatwoot API/webhook integration behind a feature flag using synthetic tenants and contacts.
- Map external inboxes/conversations to Avenize tenant-scoped CRM records; verify webhook signatures and idempotency.
- Do not sync message bodies or attachments until privacy, retention and access controls are approved.

### WP-04 — Product capability gaps (P1)
- Compare AppFlowy knowledge workflows and OpenProject planning workflows against existing Avenize Knowledge and Projects modules.
- Create native implementation tickets only for demonstrated gaps. Do not fork either product.

### WP-05 — Growth and content workflows (P1/P2)
- Evaluate OpenSEO with a mock provider first; require explicit approval for paid API credentials/usage.
- Curate Humanizer and Corey Haines skills for draft-only content and experiments.
- Keep publishing, email sends, social uploads and ad spend behind existing approvals.

### WP-06 — Optional media/voice companions (P2/P3)
- Run separate proof-of-concepts for OpenWhispr, VoiceStudio, Cap and Open Higgsfield using synthetic/non-sensitive content.
- Keep them out of the critical application bundle unless a measured user need justifies the dependency.
- Review accessibility, consent, data retention, provider terms, asset rights and Cloudflare compatibility.

## Required adoption manifest

Every candidate moved from “evaluate” to “adopt” must record:

- Upstream repository URL and immutable commit SHA
- Exact license and relevant notices at that SHA
- Whether used as reference, skill, dev dependency, service integration or copied source
- Files/components imported and modifications
- Dependency and container image scan results
- Permissions, network destinations, secrets and data processed
- Cloudflare compatibility and operational ownership
- Acceptance tests, test run URL/logs and independent reviewer
- Rollback/removal procedure and review date

## Global exit criteria

- No production code path depends on an unreviewed repository or unpinned branch.
- No third-party tool has production secrets or broad write access.
- All integrations preserve tenant boundaries and audit events.
- License review is complete for every copied or distributed component.
- Security, typecheck, unit, build and relevant integration checks pass on the exact candidate SHA.
- Independent review is recorded; author self-review does not count.
- No merge or deployment is performed by this workstream without explicit authorization.

## Current implementation state

This register is an intake and sequencing artifact. It does not claim that any upstream project has been installed, integrated, security-certified or production-approved. The first engineering follow-ups are bounded prototypes: developer-only skill curation, staging-only PentAGI assessment, and a synthetic-data Chatwoot webhook proof.
