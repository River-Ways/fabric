# Avenize Systems Engineering & Technical Excellence Framework

**Status:** Operational framework; subordinate to the Product Constitution and Excellence Constitution  
**Version:** 1.0  
**Scope:** Avenize application, backend, data, integrations, delivery pipelines and operational services  
**Execution branch:** `governance/ads-gate-non-interference`  
**Protected workstream:** Ads Gate; see [Ads Gate Non-Interference](./WORLD_CLASS_ENGINEERING_ADS_GATE_NON_INTERFERENCE.md)

## 1. Purpose and authority

This framework operationalises the existing constitutional requirements using systems engineering, reliability engineering, secure software development, architecture fitness, delivery performance and operational learning.

It does not create a new constitutional layer, replace existing acceptance criteria, or override the governance hierarchy. Where a requirement already has a canonical registry, script, contract, journey suite or production verifier, that existing control remains authoritative. This framework links evidence to those controls rather than duplicating them.

The governing hierarchy remains:

1. Product Constitution.
2. Excellence Constitution.
3. Master architecture, domain specifications and design constitution.
4. Existing machine-enforced registries, contracts, gates and acceptance suites.
5. This operational framework and its evidence registers.
6. Implementation.

If this framework conflicts with a higher layer, stop and resolve the conflict through the existing amendment process.

## 2. Operating principles

1. **System outcome over component completion.** Certify the user/business outcome across its complete dependency chain, not a page, service or repository in isolation.
2. **One canonical control per concept.** Reuse the existing governance engine, contract registry, schema manifest, route checks, security checks, acceptance suites and production verifier.
3. **Evidence before maturity.** A maturity level is earned only by current, reproducible evidence. Documentation, code presence, green builds and historical reports are not substitutes for live proof.
4. **Fail closed on critical risk.** A critical tenant-isolation, privilege-boundary, payment-integrity, data-loss or security failure blocks certification regardless of average score.
5. **Explicit uncertainty.** Use PASS, FAIL, BLOCKED, NOT TESTED, STALE or NOT APPLICABLE. Missing evidence is not a pass.
6. **Safe evolution.** Prefer small, reversible, observable changes. Record dependencies, blast radius, migration/rollback plan and customer impact before risky changes.
7. **Continuous assurance.** Certification expires when its evidence expires, a material dependency changes, a critical incident occurs, or a relevant control regresses.
8. **Ads Gate independence.** This programme must comply with the protected workstream rules. No framework activity may weaken, delay, invalidate or silently alter Ads Gate.

## 3. System inventory and boundary model

Before scoring maturity, maintain an evidence-backed inventory of the actual system boundary. Do not infer a deployable application or service merely from a folder, package, route, feature flag, database object or historical document.

Each inventory record must identify:

- Stable system/component ID and human-readable name.
- Kind: application, frontend surface, backend service, data store, integration, scheduled job, delivery pipeline or operational control.
- Business capability and user journeys supported.
- Technical owner and operational owner (named role/team; unresolved ownership is a gap).
- Runtime, repository path and deployment environment.
- Upstream/downstream dependencies and data flows.
- Identity, tenant and trust boundaries.
- Data classification, retention and recovery requirements.
- Availability/performance expectations and monitoring source.
- Current maturity, evidence links, last verified time and next review trigger.

### Initial inventory boundary — evidence to reconcile

The repository establishes the presence of a Vite/React application, Supabase-backed data/authentication and edge-function integration, Capacitor mobile packaging, Vercel dependencies, Cloudflare deployment tooling, and CI/governance automation. This is a discovery boundary, not proof that every target is deployed, active, supported or production-authoritative.

| Area | Initial evidence anchor | Inventory status |
|---|---|---|
| Web application | `package.json`, Vite scripts, route governance | DISCOVERED — full route/journey ownership reconciliation required |
| Mobile packaging | Capacitor dependencies and mobile scripts | DISCOVERED — platform build/release/runtime state NOT TESTED |
| Authentication and tenant data | Supabase client, migrations, contract registry | DISCOVERED — live project state requires fresh production verification |
| Edge integrations and scheduled work | Supabase function sources and governance inventory scripts | DISCOVERED — deployed inventory must be reconciled against provider state |
| Hosting and delivery | Vercel and Cloudflare configuration/workflows | DISCOVERED — production authority/cutover state must follow the separate approved deployment workflow |
| CI and engineering controls | `.github/workflows/`, governance registry, `scripts/engineering_health.py` | DISCOVERED — each workflow's current execution and branch protection must be verified |

No application/service count, availability figure, production maturity score or deployment status is asserted by this initial table.

## 4. Maturity model

Every in-scope system and critical journey is rated independently. The programme target is L5, but no system is declared L5 by aspiration or by the score of another system.

| Level | Name | Minimum proof |
|---|---|---|
| L1 | Inventoried | Boundary, owner, users, journeys, dependencies, data classes and deployment targets are recorded. Unknowns are explicit. |
| L2 | Specified and designed | Requirements are traceable to business outcomes; architecture/data-flow and trust-boundary diagrams exist; threats, failure modes, SLO candidates, recovery and acceptance criteria are defined. |
| L3 | Verified | Unit, integration, contract, security, accessibility, performance and end-to-end tests appropriate to risk pass; negative controls prove critical safeguards; evidence is reproducible. |
| L4 | Production validated | The real deployed version is identified; critical journeys pass against production or a production-equivalent environment; operational ownership, alerts, runbooks, backups and restore evidence exist; SLOs are measured. |
| L5 | Continuously assured | L3/L4 evidence is continuously refreshed; SLO/error-budget and delivery metrics are reviewed; resilience/recovery exercises and independent challenge occur; regressions trigger automated blocks or incidents; learning is fed back into tests and design. |

### Certification rules

- A system cannot skip a level. Evidence must satisfy every lower level.
- A critical journey is capped at the lowest maturity of any critical dependency in its path.
- A material unverified dependency caps the dependent journey at L2.
- A missing production verification caps production certification at L3, even if local tests pass.
- A critical security, tenant-isolation, payment-integrity or data-integrity failure is an automatic FAIL and blocks release/certification.
- Averages may be used for trend reporting only; they must never hide a critical failure.
- Each rating must include assessor, commit/build/deployment identity, environment, test/evidence references, timestamp, expiry/review trigger and unresolved risks.

## 5. Required engineering dimensions

Every in-scope system and critical journey must be assessed across these dimensions. Use existing gates wherever they already cover the requirement.

### 5.1 Requirements and traceability

Maintain a trace from stakeholder/business need → measurable requirement → architecture decision → implementation → test → production observation. Each requirement has a stable ID, priority, owner, acceptance condition and status. Orphaned requirements and untraced critical code paths are reported.

### 5.2 Architecture and dependency integrity

Maintain current context, container/component, data-flow and dependency views at a level proportionate to risk. Identify single points of failure, shared blast radius, circular dependencies, duplicate sources of truth, coupling and hidden runtime dependencies. Architecture decisions record context, options, decision, consequences and revisit trigger.

### 5.3 Security and privacy

Apply threat modelling to identity, tenant isolation, platform administration, secrets, data access, uploads, webhooks, payments, AI and third-party integrations. Verify server-side authorization and negative controls. Map personal/business data flows, purpose, retention, deletion, processors and international transfers. Security controls are never certified from client-side UI checks alone.

### 5.4 Data correctness and lineage

For every important business metric and decision, identify source records, transformations, aggregation window, freshness, ownership, provenance and known limitations. Distinguish USER ENTERED, SYSTEM CAPTURED, AI INFERRED and USER CONFIRMED. Never convert missing, stale or low-sample data into plausible-looking numbers. Reconcile migrations, deployed schema, RPC signatures, event contracts and consumers.

### 5.5 Reliability and resilience

For each production service, define user-centred SLIs and service-level objectives (SLOs) based on observed baseline and business criticality. At minimum consider availability/success rate, latency, error rate, data freshness and durability where applicable. Define measurement window, exclusions, alert thresholds and owner. Do not invent numeric targets before measuring the baseline and approving the objective.

Use error budgets to balance release velocity and reliability. When an error budget is exhausted, pause non-essential risky changes and prioritise reliability until the agreed recovery condition is met. Test timeout, retry, idempotency, partial failure, queue/backlog, rate-limit, provider outage, degraded dependency, restore and rollback behaviour.

### 5.6 Performance and accessibility

Measure actual user journeys, not only synthetic component benchmarks. Record p50/p95/p99 latency where sample size permits, first-load and interaction performance, bundle impact, mobile/network conditions, WCAG 2.2 AA results, keyboard operation, screen-reader semantics and reduced-motion behaviour. Preserve the stricter existing Excellence Constitution budgets.

### 5.7 Delivery and change safety

Track DORA-style measures with explicit definitions and source data: deployment frequency, lead time for changes, change failure rate and failed-deployment recovery time. Do not infer these from commit counts. Every production change has a reviewed diff, scoped checks, deployment identity, smoke verification, rollback/forward-fix plan and post-deploy observation. Separate implemented, verified, integrated and released states.

### 5.8 Operations and observability

Every production-critical service has an accountable owner, actionable alerts, dashboards/logs/traces as appropriate, correlation IDs, runbooks, escalation route, incident severity and post-incident learning. Alerts must identify an actionable symptom and avoid exposing secrets or unnecessary personal data. A dashboard without alert ownership and response procedure is not operational assurance.

### 5.9 Recovery and continuity

Define RTO/RPO by data/service criticality and obtain explicit business approval. Verify backups exist, are protected and are restorable; record restore-test evidence, not just backup job success. Exercise dependency outage, credential rotation, data recovery, rollback and incident communications. A recovery plan without a successful exercise remains unverified.

### 5.10 Cost and engineering economics

Track actual provider spend and meaningful unit economics where evidence exists: cost per active business, cost per meaningful workflow, storage/egress per tenant, support burden and cost of reliability. Distinguish measured cost, estimate and forecast. Prefer efficient architecture and free/low-cost options consistent with approved budgets; no paid plan or spend commitment is authorised by this framework.

### 5.11 Human factors and cognitive load

Measure the work users must do to reach outcomes: steps, decisions, errors, recovery effort, time-to-value, accessibility and support demand. For engineering teams, identify ownership ambiguity, excessive handoffs and cognitive load. Simplify the system before adding abstraction, services or new routes.

### 5.12 Governance and learning

Every significant incident, defect class and near miss produces a proportionate learning action: fix, test, observability improvement, runbook change or architecture decision. Acceptance suites ratchet upward after a verified closure. Exceptions require owner, rationale, compensating control, expiry/review date and explicit approval.

## 6. Journey-first assurance

A journey is the unit of product acceptance and cross-system maturity. Maintain a journey register with:

- Journey ID, user/persona and business outcome.
- Entry conditions, steps, decision points and completion signal.
- Systems, APIs, data stores, providers and permissions involved.
- Happy path, alternate paths, empty/loading/error/denied/offline/expired-session states.
- Security and tenant-isolation assertions.
- Performance/accessibility expectations.
- Acceptance suite, production smoke and telemetry/event evidence.
- Current status, maturity, blockers, owner and last verified build.

At minimum, reconcile the canonical journeys already named in the Excellence Constitution: onboarding, sales and payment, plus meetings and any other revenue-, identity-, data- or trust-critical paths found in the actual product. Do not create a second journey catalogue if a canonical register already exists; extend the authoritative one.

A journey passes only when its business outcome is persisted correctly, permissions are respected, failures recover honestly and evidence can be independently reproduced.

## 7. Metrics and review cadence

Use existing engineering-health and governance commands as the initial aggregation layer. Do not create a second health dashboard or parallel release gate.

| Cadence | Review | Required output |
|---|---|---|
| Every change | Diff, scoped tests, security impact, contract/architecture impact, protected-workstream check | Change evidence and explicit status |
| Every deployment | Build/deployment identity, smoke, critical journeys, errors, rollback readiness | Deployment verification record |
| Daily while actively changing a critical system | Failed checks, incidents, blockers, stale evidence, deployment status | Honest operating snapshot |
| Weekly | SLO/error-budget trend, journey maturity, defect recurrence, delivery metrics, cost trend | Prioritised improvement decisions |
| Monthly | Dependency/threat/data-flow review, backup/restore status, ownership and exceptions | Updated system risk and assurance register |
| Quarterly or after major change | Independent challenge, resilience exercise, maturity recertification | Signed certification or explicit gap statement |

Cadence may be tightened for critical systems. A review that did not execute is NOT TESTED, not completed.

## 8. Change classification and required controls

| Change class | Examples | Minimum controls |
|---|---|---|
| Documentation-only, isolated | Framework, runbook, architecture note | Diff review, hierarchy check, protected-path check |
| Local implementation | Component or isolated module | Unit/type/lint tests, journey impact, accessibility/performance where relevant |
| Shared contract | RPC, schema, event, shared component, permission model | Dependency map, compatibility analysis, negative controls, migration/rollback plan, full affected suites |
| Security or data boundary | RLS, platform admin, secrets, tenant scope, retention | Threat review, adversarial/negative tests, independent review; critical failures block |
| Financial or provider workflow | Checkout, webhook, subscription, entitlement, attribution | Idempotency/signature/ledger tests, controlled provider proof, reconciliation and rollback plan |
| Delivery/production boundary | CI, hosting, environment, DNS, release routing | Explicit impact assessment, candidate verification, owner approval for irreversible/high-risk production action |
| Ads Gate protected surface | Consent, pixel, tracking, Ads tests/evidence, payment proof or its delivery chain | Ads Gate workflow only; this programme stops and defers |

## 9. Evidence register contract

The programme's evidence register must use one row per system × journey × dimension, or reference a canonical evidence record. Required fields:

`record_id, system_id, journey_id, dimension, requirement_id, maturity_level, status, evidence_uri, commit_sha, build_or_deployment_id, environment, observed_at, expires_at_or_trigger, assessor, owner, blocker_ids, risk_ids, notes`

Allowed status values: `PASS`, `FAIL`, `BLOCKED`, `NOT TESTED`, `STALE`, `NOT APPLICABLE`.

Rules:
- Evidence must be attributable to a specific version and environment.
- Store the smallest reproducible evidence reference; do not paste secrets, tokens, customer data or raw sensitive payloads.
- A screenshot alone cannot prove backend, authorization, payment or persistence behaviour.
- Historical evidence must be visibly labelled historical.
- If a live provider check requires credentials or human action that are unavailable, record BLOCKED with the exact prerequisite.
- Do not create fabricated sample customers or transactions to inflate coverage.

## 10. Initial implementation sequence

This framework is intentionally additive. Implementation proceeds in bounded increments:

1. **Reconcile the existing control plane.** Map constitutional clauses to existing registries, scripts, CI jobs, acceptance suites and production verifiers. Mark duplicate, missing, stale and unowned controls without changing their behaviour.
2. **Build the verified inventory.** Discover actual applications, routes, services, edge functions, stores, integrations, scheduled work and delivery targets from source and provider evidence. Distinguish repo-present from deployed/active.
3. **Map critical journeys.** Connect user outcomes to systems, data, trust boundaries and acceptance evidence.
4. **Establish maturity baselines.** Assess every in-scope system/journey/dimension; unknowns remain NOT TESTED or BLOCKED.
5. **Prioritise critical gaps.** Fix P0 security/data-integrity and critical journey failures first, then reliability, performance, accessibility, maintainability and cost.
6. **Automate only proven gaps.** Extend existing governance/CI controls where possible. Before shared workflow or code changes, complete the Ads Gate non-interference assessment.
7. **Certify and continuously assure.** Require independent challenge for L4/L5 claims and automatically expire stale evidence.

No production changes, provider configuration changes, DNS changes, secret changes, paid service upgrades or customer-data mutations are authorised by this framework alone.

## 11. Initial status — honest baseline

| Work item | Status | Evidence / limitation |
|---|---|---|
| Existing Product and Excellence constitutions inspected | PASS | Hierarchy and requirements inspected on this branch |
| Existing contract registry and governance enforcement registry inspected | PASS | Existing canonical contract and rule IDs identified |
| Existing engineering health command centre inspected | PASS | `scripts/engineering_health.py` aggregates application, governance, production, database, security, tests, performance, errors and deployment signals |
| Repository system boundary | PARTIAL | Several technical areas discovered; complete inventory and provider reconciliation not performed |
| Critical journey register reconciliation | NOT TESTED | Canonical journeys identified; complete source-to-runtime mapping not performed |
| Per-system L1–L5 maturity baseline | NOT TESTED | No scores assigned without evidence |
| SLO baselines and error budgets | NOT TESTED | Current measurements and approved objectives not established here |
| DORA delivery metrics | NOT TESTED | Source data and calculation windows not reconciled |
| Recovery/restore exercises | NOT TESTED | No fresh execution evidence collected in this work |
| Ads Gate non-interference | ISOLATED | This change is documentation-only on the dedicated branch; no protected source, CI, evidence or production configuration changed |
| Independent review and integration | PENDING | Must occur before any merge |

## 12. Completion definition

The framework is operational only when the inventory, journey map, traceability and evidence register are maintained from real sources; critical controls are enforced by the existing governance system; maturity claims are reproducible; stale evidence is detected; and independent review confirms the controls work.

The target is L5 for every in-scope application, service and critical journey. Until each has evidence satisfying L5, its status remains below L5 or NOT TESTED. Avenize must report the truth, not a programme-wide average.
