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
| P0 / SECURITY HOLD | [PentAGI](https://github.com/vxcontrol/pentagi) | Security / release assurance | Use only as an isolated, authorized staging-assessment harness. Do not run the upstream default deployment against Avenize or provide production access. | Upstream LICENSE is MIT, but the repository also contains an EULA for the product and pre-built images. Pin reviewed source commit `cffed9485aa1cca70762cd08a57ac62a80406258`; do not use floating `main` or `latest`. Security release notes identify CVE-2026-14784 in versions through 2.1.0 when `DOCKER_INSIDE=true` exposed the host Docker socket to worker sandboxes. Require a separate disposable worker daemon; leave `DOCKER_SOCKET` empty; use `DOCKER_INSIDE_HOST` with TLS and `DOCKER_INSIDE_POLICY_TESTS=true`; confirm failed preflight disables agent Docker access. Never give agents the host socket or host Docker certificates. Bind the UI to loopback behind a controlled tunnel, pin image digest, allowlist staging target and egress, use synthetic data and a dedicated budget-limited LLM key. | Signed scope/authorization; isolated disposable target and worker; verified agent sandbox isolation; no host socket/host certificates/production secrets; bounded egress and target allowlist; reproducible report; independently triaged and retested findings. |
| P0 | [Graphify](https://github.com/Graphify-Labs/graphify) | Engineering navigation / codebase understanding | Evaluate as a developer-only code graph to accelerate impact analysis across routes, services, SQL migrations and edge functions. | No LICENSE file was found at the checked repository path during intake; treat as **HOLD** for installation or code reuse until upstream licensing is confirmed. If license is confirmed, pin commit and inspect parser/indexing behavior, telemetry and data retention. Keep private source and generated graph local/private. | Indexes a clean checkout; useful symbol/call/dependency queries; no source upload; stale-index detection; measured query usefulness; license verified. |
| P0 | [Matt Pocock skills](https://github.com/mattpocock/skills) | TypeScript / React engineering | Curate specific skills into the developer workflow; do not install the whole collection blindly. | Upstream LICENSE checked during intake: MIT. Still review skill instructions and executable hooks individually; pin exact commit before copying. | Selected skills have pinned SHA, local review record and examples; typecheck/tests/build unchanged or improved. |
| P0 | [Ponytail](https://github.com/DietrichGebert/ponytail) | Agentic engineering workflow | Evaluate as a constrained coding-agent workflow; adopt only useful planning/review conventions. | Upstream README and LICENSE checked during intake: MIT; the project supplies skill prompts and optional lifecycle hooks. Review hook behavior and permissions; do not enable hooks that can perform unapproved writes/deploys. Pin exact commit. | Sandbox-only execution; no unapproved write/deploy actions; patch quality and test evidence recorded. |
| P0 | [RTK](https://github.com/rtk-ai/rtk) | Developer tooling / token-efficient CLI | Candidate for developer-only command-output reduction; evaluate the OSS edition first. | Upstream documents multiple editions: OSS edition Apache-2.0; full binary combines Apache-2.0 and BUSL-1.1; proxy edition BUSL-1.1. Select only the Apache-2.0 OSS distribution unless a separate commercial/license review approves otherwise. Verify release artifact checksums and hooks before installation. | Verified upstream URL, immutable release/SHA, selected edition/license, checksum/signature and isolated CLI test; confirm commands and output remain correct. |
| P0 | [Emil Kowalski skills](https://github.com/emilkowalski/skills) | UI motion / interaction quality | Curate motion and interaction guidance for Avenize's premium interface; apply to existing components, not a wholesale redesign. | Upstream LICENSE checked during intake: MIT. Pin exact commit and inspect any scripts/hooks. Respect reduced-motion and accessibility. | Motion review checklist; reduced-motion behavior; keyboard/accessibility checks; performance budget. |
| P1 / DEFER | [Chatwoot](https://github.com/chatwoot/chatwoot) | CRM / Tickets / customer portal | Avenize already has native Tickets (`tickets`/`ticket_replies`) and Live Chat (`chat_conversations`/`chat_messages`). Do not add a parallel inbox. First resolve the existing communication ledger's MSG-01 canonical-conversation decision and LC-01 assignment/dispatch read-scope decision. Revisit Chatwoot only if a measured gap remains (for example, external-channel connectors or shared agent workspace); then integrate through API/webhooks rather than forking. | Core and enterprise licensing differ; verify exact edition/license, deployment requirements, data residency, webhook signing, API scopes and maintenance burden. Existing Avenize conversation stacks must be mapped before integration. | Decision record names the canonical model; CRM contact mapping is tenant-safe; signed webhook verification; idempotency; audit log; opt-in data sync; sandbox end-to-end test; no duplicate ticket/conversation state. |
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


## Intake verification notes (2026-11-17)

The following license checks were performed against upstream repository files during intake, not against pinned release artifacts:
- PentAGI: `vxcontrol/pentagi` contains an MIT LICENSE and a separate `EULA.md`. MIT source licensing does not remove the need to review the EULA, bundled components and image distribution terms.
- Ponytail: upstream README identifies the project and LICENSE is MIT. Optional lifecycle hooks remain disabled until inspected.
- Matt Pocock skills: upstream LICENSE is MIT.
- Emil Kowalski skills: upstream LICENSE is MIT.
- RTK: upstream documents three editions; the OSS edition is Apache-2.0, while the full binary combines Apache-2.0 and BUSL-1.1 and the proxy edition is BUSL-1.1. Do not install an ambiguous/latest binary.
- Graphify: a LICENSE file was not found at the checked path; treat as hold until the repository owner confirms licensing.

These are intake observations only. No repository has been cloned, installed, executed or approved for production. Before adoption, resolve each upstream to an immutable commit and verify the license and artifact at that exact revision.


## Avenize-native capability check — Chatwoot decision

Source inspection of the current main baseline (`ac47415d0a2173cb35f27fc6c0da735d28c5ee85`) confirms:
- `src/pages/Tickets.tsx` uses the native `tickets` and `ticket_replies` tables.
- `src/pages/LiveChat.tsx` uses `chat_conversations` and `chat_messages`, with Supabase Realtime updates.
- `docs/COMMUNICATION_COLLABORATION_GAP_LEDGER.md` already records MSG-01 as fragmented conversation stacks with the canonical model unresolved, and LC-01 as an open product decision on whether reads should be assignment/dispatch-scoped rather than business-wide.
- `tests/database/29_live_chat_read.sql` proves member reads and cross-tenant denial for the currently documented business-wide model; it does not resolve the narrower assignment-scope product decision.

**Decision:** Chatwoot is not an immediate implementation dependency. Resolve Avenize's native conversation model and authorization scope first. Only integrate Chatwoot if an evidenced capability gap remains. This avoids duplicating tickets, conversations, messages and CRM relationships.


## PentAGI isolation gate — do not run the default stack

Upstream source review identified a material deployment risk: PentAGI's documented default Docker-socket mode runs the main service as root and grants it Docker daemon access to create and manage worker containers. A compromised or misconfigured agent path could therefore cross from target testing into host/container control. The upstream documentation also distinguishes a remote worker Docker endpoint with a policy preflight from legacy socket mode; the legacy socket path does not run that preflight.

**Mandatory before any Avenize assessment:**
1. Use a disposable, isolated host/VM and dedicated worker daemon; never mount the host's production Docker socket or host Docker client certificates into the PentAGI backend or agent containers.
2. Prefer a separately authenticated Docker-in-Docker/worker-node endpoint with the upstream policy preflight enabled and verified. If the sandbox fails its policy test, agent Docker access must remain disabled.
3. Bind PentAGI's UI to loopback (default `127.0.0.1:8443`) and access it only through an approved local tunnel; do not expose it publicly.
4. Set a strict allowlist containing only the explicitly authorized staging host/IP and required ports. Deny access to production domains, metadata endpoints, internal networks, Cloudflare control planes and unrelated customer infrastructure.
5. Restrict outbound egress from agent containers; upstream documentation notes that the backend proxy does not automatically constrain worker/scraper/other service egress.
6. Use synthetic test data and a dedicated, budget-limited model credential. Never supply Avenize production keys, service-role keys, customer data or payment credentials.
7. Confirm written target authorization, time window, prohibited techniques and stop conditions before execution.

**Reviewed upstream revision:** `vxcontrol/pentagi@cffed9485aa1cca70762cd08a57ac62a80406258`. This is a source pin, not proof that a matching container image has been built or deployed. Verify image provenance and digest against this source before use.

**Current state:** source/configuration review only. PentAGI has not been installed or run, and no Avenize target has been scanned. The exact staging target and approved scope remain prerequisites.
