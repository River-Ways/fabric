# Avenize Download–Install–Integrate Workfile
**Work item:** AVZ-DII-001  
**Date:** 2026-12-29  
**Base:** `integration/avenize-master-workstream-20261228`  
**Working branch:** `integration/avenize-download-install-workflow-20261229`  
**Purpose:** Convert proven external patterns into a bounded, source-mapped Avenize improvement programme without duplicating existing capabilities or delaying the active release work.

## 0. Execution contract

This is a controlled implementation workfile, not a claim that every listed gap is confirmed or that any capability is production-ready.

Use the sequence:

1. **Baseline:** inspect the current workstream branch, open PRs, exact source, migrations, tests and existing release register.
2. **Pinpoint:** classify each candidate as EXISTING/EQUIVALENT, EXISTING/BROKEN, PARTIAL, MISSING, CONFLICTING EVIDENCE, or EXTERNAL/PRODUCTION BLOCKER.
3. **Map:** name the exact Avenize entry point and owner before changing code.
4. **Acquire:** download only the smallest useful upstream source/pattern. Review license, provenance, maintenance, dependency footprint, security and compatibility.
5. **Install/adapt:** prefer copying a small independently useful implementation or adapting the design pattern. Never vendor an entire external application or create a competing canonical system.
6. **Prove:** test-first where behavior changes; reproduce the original defect; add negative controls and clean fixtures; run focused tests and regression gates on the exact SHA.
7. **Integrate:** validate the full customer journey and cross-module effects.
8. **Close:** update the single master register with commit, command, environment, evidence, remaining risks and next dependency.

### Non-negotiable boundaries
- Product Constitution and ACES-001 remain authoritative.
- Postgres RLS remains the authorization boundary; do not add a second permission model.
- Reuse canonical tasks, notifications, claims, business_events, meetings/activity, identity and existing data models.
- No direct push to `main`.
- No production DNS/cutover/promotion, production migrations, destructive customer-data changes, live payment/refund, secret disclosure/permission expansion or paid upgrade without the required owner approval.
- Do not spend money or add paid dependencies.
- Keep the existing production fallback intact.
- The active rebrand, Ads Gate and master integration workstreams remain ahead of optional benchmark enhancements.
- Implemented, verified, integrated, released and certified are separate states.

## 1. Verified Avenize baseline anchors

These are source anchors found on the selected integration branch. Their presence proves source exists, not that live production has the corresponding migration or that every user journey works.

| Capability | Existing Avenize entry point | Evidence / current interpretation | Required action |
|---|---|---|---|
| Product and security rules | `docs/constitution/AVENIZE_PRODUCT_CONSTITUTION.md`, `AGENTS.md`, `docs/engineering/AVENIZE_COMPLETE_ENGINEERING_STANDARD.md` | Canonical composition, RLS-only authorization, evidence and release safeguards are explicit. | Preserve; use as acceptance constraints. |
| Work-item execution | `docs/engineering/ENGINEERING_WORK_ITEM_TEMPLATE.md` | ACES-001 already provides the work-item contract. | Use this template; do not add another process template. |
| Business event spine | `supabase/migrations/058_business_event_bus.sql`, `src/lib/businessOS.ts` | Event table/processor and client wrapper exist in source. | Inspect current processor, handlers, retry/idempotency and caller coverage before changing. |
| Context graph | `supabase/migrations/060_context_graph_ontology_trust.sql`, `supabase/migrations/087_context_graph_wiring.sql`, `src/lib/businessOS.ts` | Generic entity relationships and graph traversal/wiring exist in source. | Test actual cross-domain persisted journeys and service-role/internal writer behavior; do not create another graph. |
| Production contract | `scripts/generate_contract_manifest.py`, `supabase/contract/production_contract.json`, `scripts/governance/checks.py` | Generated contract manifest and determinism check exist. | Reuse to detect frontend-to-schema drift; verify generated artifacts and deployed contract. |
| Workflow / approvals | Existing workflow/approval foundations are referenced in the master checklist and schema manifest, including `approval_templates`. | Exact active routes, RPCs, state transitions and deployed state are not yet mapped in this workfile. No absence is inferred. | Search current branch and map canonical tables, RPCs, UI entry points and tests before proposing any implementation. |
| AI / knowledge | `src/lib/businessOS.ts`, existing context graph and Avenize MCP direction | Business context and intelligence foundations exist. | Map actual retrieval, provenance, authorization-at-query-time and agent action controls before adding anything. |
| Release and evidence | `MASTER_CLOSURE_CHECKLIST.md`, `docs/intelligence/OPERATIONAL_TRUTH_RECOVERY_AUDIT.md`, Ads Gate scripts | Existing release gates and operational scenarios exist, but snapshots are dated and some evidence is explicitly unverified/external. | Reconcile against the current master branch, current provider and live-safe evidence; never copy old status as current. |

### Source snapshot references
- `AGENTS.md` SHA: `625371870cb4ae04a56ea32eb41549fc16d7a01a`
- `MASTER_CLOSURE_CHECKLIST.md` SHA: `96df98e7dd6b71b6f5dc267f3df7dfeb1e7d18c9`
- `docs/intelligence/OPERATIONAL_TRUTH_RECOVERY_AUDIT.md` SHA: `3ea3011de40dbb33ecd8d5b89e5123a3d33af0a9`
- `docs/BUSINESS_OWNER_PRODUCT_GAP_AUDIT.md` SHA: `afbd9154f9f3e93a51818c1499a5159a13be1a00`
- `src/lib/businessOS.ts` SHA: `85b5e90fcd16ff6ee3160192a9ce44a817c932cc`
- `supabase/migrations/058_business_event_bus.sql` SHA: `df1407ff625168a88c70b56a87c2156cdec5c32f`
- `supabase/migrations/087_context_graph_wiring.sql` SHA: `a513591706a3cec667a545c8b731db9f26820843`

## 2. External benchmark acquisition register

### OpenWorkspace — primary reference
Repository: https://github.com/dream-num/openworkspace  
Architecture: https://github.com/dream-num/openworkspace/blob/main/docs/architecture.md  
Authorization: https://github.com/dream-num/openworkspace/tree/main/docs/modules/authorization  
Automation: https://github.com/dream-num/openworkspace/tree/main/docs/modules/automation  
Knowledge: https://github.com/dream-num/openworkspace/tree/main/docs/modules/knowledge  
License reported in repository README: Apache-2.0 (re-check the exact license and notices for any source file before reuse).

Learn selectively:
- One execution contract for UI/API/CLI/MCP/jobs.
- Authorization evaluated at the actual resource/action boundary.
- Durable workflow runs, waits, retries, resumability and run history.
- Event correlation/causation and failure visibility.
- Permission-filtered retrieval with source provenance.
- Automated package/module boundary checks.

Caveat: OpenWorkspace's architecture document identifies parts of its target architecture that are not fully implemented. Treat docs as design claims; require source and tests before copying behavior.

### Existing Avenize benchmark material to reuse before searching further
- `docs/architecture/HULY_DEEP_SOURCE_BENCHMARK_2026-10-09.md`
- `docs/architecture/HULY_HORILLA_DEPTH_BENCHMARK_2026-10-08.md`
- `docs/architecture/HULY_HORILLA_SOURCE_DEPTH_COMPARISON_2026-10-09.md`
- `docs/BUSINESS_OWNER_PRODUCT_GAP_AUDIT.md`

Do not launch a broad benchmark crawl until these are reconciled and the current source confirms a real gap.

## 3. Gap candidates and precise integration destinations

Priority reflects customer/security/release impact, not novelty. All candidates start UNVERIFIED until inspected.

| Order | Candidate gap / outcome | Avenize destination to inspect first | Benchmark pattern | Minimum acceptance evidence | Decision gate |
|---:|---|---|---|---|---|
| 1 | **Truthful release baseline** — know exact deployed artifact, migrations, edge functions, config and authenticated journey status | `MASTER_CLOSURE_CHECKLIST.md`; `docs/intelligence/OPERATIONAL_TRUTH_RECOVERY_AUDIT.md`; `scripts/verify-production.sh`; `scripts/verify_production_contract.py`; `scripts/governance/avenize_governance.py`; current Vercel/Cloudflare deployment config | OpenWorkspace verification discipline; contract-first engineering | Current branch/PR map; exact candidate SHA; live-safe provider evidence; current migration/function inventory; blocked checks honestly classified | P0; do not change production or hosting as part of this work |
| 2 | **Authorization completeness** — prove actor, tenant, resource and action scope including internal service actors | RLS migrations/policies; SECURITY DEFINER RPCs; `scripts/security_launch_audit.py`; `scripts/governance/checks.py`; `src/lib/AuthContext` and existing authorization helpers | OpenWorkspace resource-level checks and common execution pipeline | Member/owner/non-member/deactivated/anonymous/internal actor matrix; cross-tenant negative controls; no platform-admin privilege for customer businesses | P0; no new authorization system |
| 3 | **Durable workflow and approvals** — every handoff has accountable owner, decision rights, due/escalation, rejection/rework, retry and history | First map current `workflows`, `approval_templates`, `approval_actions`, task/notification tables, relevant RPCs, Edge Functions and UI routes on selected branch | OpenWorkspace automation/approval runs, wait/resume/retry/history | One real seeded workflow completes end-to-end; denied actor cannot approve; duplicate/retry safe; timeout/reassignment and audit visible | P1 after current source map; add only missing lifecycle behavior |
| 4 | **Event delivery and cross-module reliability** — important actions have traceable downstream effects and safe recovery | `business_events`; `process_business_event`; `business_event_handlers`; `src/lib/businessOS.ts`; migrations 058/087 and later event-bus migrations; event recovery/dispatch functions | Correlation/causation, durable delivery, retries, replay, idempotency and loop protection | Clean-fixture cross-module journey; original-defect negative control; duplicate replay has one business effect; failed handler can recover; audit/event linkage | P1; preserve best-effort event isolation |
| 5 | **Permission-aware business knowledge** — answers and recommendations cite authorized source records | Existing graph/ontology/claims/metrics, `src/lib/businessOS.ts`, MCP/AI functions, RLS and query RPCs | OpenWorkspace provenance-aware search/knowledge graph | Retrieval respects RLS and record scope; every material answer links to source; inference never becomes fact; prompt injection cannot expand authority | P1/P2; no new vector store until existing retrieval is mapped |
| 6 | **Module and capability contracts** — UI/API/automation/agent invoke the same governed operation | `scripts/generate_contract_manifest.py`; production contract; RPCs; Edge Functions; module capability and entitlements checks | OpenWorkspace shared execution pipeline and module boundary rules | Contract tests prove equivalent authorization/validation/idempotency for supported entry points; no duplicate business logic | P2; introduce only minimal shared contract |
| 7 | **First-value and portability** — customer reaches a real result quickly and can safely move data | Onboarding, import/export, customer activation, CRM and first-run routes; current gap audit | Best-in-class onboarding/import preview/validation/recovery patterns | Fresh tenant can import preview→map→validate→dedupe→dry-run→commit and complete one workflow; export is scoped and complete | P1 if it blocks target customer activation; otherwise post-release |
| 8 | **Global business correctness** — money, entity, locale, timezone and reporting semantics remain correct | Currency/FX/tax migrations and RPCs; organization consolidation; locale formatter/catalog gates; reporting/export consumers | Mature accounting/ERP multi-currency and multi-entity patterns | No implicit FX=1; immutable FX source/time; rounding/tax rules; entity/role scope; locale/timezone/RTL tests | P0 for any advertised unsupported money behavior; avoid speculative country features |
| 9 | **Recovery and operations** — backup/restore, integration health, incidents and support have owners | Existing recovery/backup scripts, webhook/email dispatch, support/SLA, operational audit and runbooks | Durable job recovery, run history, health state and incident workflows | Safe non-production restore drill; failed-job retry; integration health/disconnect; support ownership and escalation | P0/P1 based on release scope; production drill needs authorization |
| 10 | **AI delegated execution** — agent actions inherit explicit actor, tenant, scopes and approval | MCP tools, AI gateway/edge functions, `get_current_staff()`, RPC grants/RLS, audit/event ledger | Human/program/agent shared capability execution with explicit delegation | Unauthorized agent denied; consequential action requires preview/approval; tool invocation audited; service identity cannot impersonate platform admin | P2 after auth and capability contracts |

## 4. Download–install rules

For each external candidate:
1. Pin repository URL, branch/tag/commit SHA and exact file paths.
2. Read LICENSE, NOTICE, dependency manifests and security advisories.
3. Download only files needed for the specific gap; retain upstream attribution and notices.
4. Compare upstream code against Avenize's canonical interfaces and threat model.
5. Record imported lines/files, local adaptations and upstream version.
6. Add tests proving the Avenize behavior, including negative and failure paths.
7. Reject the candidate if it adds an overlapping database, event bus, task system, identity model, permission system, provider spend or material maintenance burden.

No third-party source is copied by this workfile alone.

## 5. First implementation batches

### Batch A — source truth and gap confirmation
- Reconcile the selected integration branch with the actual current master workstream and open PR queue.
- Inspect all current Avenize workflow/approval/event/knowledge entry points and their tests.
- Resolve old benchmark and readiness contradictions against current source.
- Produce a compact evidence ledger with confirmed defect vs missing vs existing/unverified.
- Do not write production state.

### Batch B — smallest high-value code fix
- Select the first confirmed P0/P1 defect that is isolated and can be regression-tested locally.
- Add a failing test/negative control first.
- Implement the smallest fix in the existing canonical entry point.
- Run targeted tests, typecheck and relevant governance/security checks.
- Update this file and the master register with exact evidence.

### Batch C — reuse one proven external implementation
- Only after Batch A confirms a gap and Batch B does not reveal a higher release blocker.
- Download the smallest reusable upstream component/pattern.
- Adapt behind existing Avenize contracts.
- Verify integration and rollback before any release proposal.

## 6. Acceptance and closeout ledger

| ID | Status | Evidence required | Current state |
|---|---|---|---|
| DII-00 | Baseline branch aligned | Exact branch SHA, open PRs and register reconciliation | IN PROGRESS |
| DII-01 | External source reviewed | Exact upstream commit/files/license/dependency/security review | NOT STARTED |
| DII-02 | Avenize gap confirmed | Current source + failing test or reproducible user journey | NOT STARTED |
| DII-03 | Entry points mapped | Exact files, migrations, RPCs, routes, functions and tests | PARTIAL |
| DII-04 | Fix integrated | Commit SHA and minimal diff | NOT STARTED |
| DII-05 | Verified | Test command, SHA, environment, raw results and negative controls | NOT STARTED |
| DII-06 | End-to-end integrated | Full customer journey and cross-module assertions | NOT STARTED |
| DII-07 | Released/certified | Authorized release and live evidence | BLOCKED until separately approved |

### Evidence discipline
- A source file or migration is not proof of live deployment.
- A successful build is not proof of the business journey.
- A merged PR is not proof of production behavior.
- GitHub Actions jobs that fail before runner allocation are external runner blockers, not code test results.
- Every final status must state exact SHA, command/scenario, environment, result, timestamp and artifact.

## 7. Immediate next action

Continue with Batch A on this branch: inspect the current workflow/approval/event/knowledge code and test entry points, reconcile the actual master integration branch and open PRs, then select the first confirmed P0/P1 defect for a bounded test-first fix. Keep the existing Ads Gate and rebrand critical path intact.
