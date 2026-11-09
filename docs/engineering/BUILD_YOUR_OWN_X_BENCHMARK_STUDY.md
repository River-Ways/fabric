# Increment 3 — Benchmark Repository Engineering Study

**Status:** Focused source study complete; Avenize implementation decisions proposed, not yet adopted.  
**Date:** 2026-11-09  
**Scope:** Inspect selected primary-source architecture and engineering documents, extract transferable principles, and map them to concrete Avenize work. This is not a claim that these repositories were exhaustively audited or that their entire codebases are defect-free.

## Executive decision

Avenize should not copy any benchmark repository wholesale or add new infrastructure merely because a large project uses it. Adopt the engineering controls that solve measured Avenize problems while preserving the existing Vite/React, Supabase/PostgreSQL, Cloudflare and canonical domain architecture.

The strongest transferable lessons from this focused study are:

1. **Supabase:** authorization must be tested as executable database behavior under the actual roles; prove denied writes leave the targeted row unchanged; explicitly scope policies and secure definer functions.
2. **Temporal:** design for retries and process failure; separate deterministic orchestration from side-effecting activities; inject faults at the exact boundary and assert that the fault was reached.
3. **PostHog:** enforce ownership boundaries around product capabilities; keep product-specific backend/frontend/tests together; promote shared packages only after real second use.
4. **Kubernetes:** treat production systems as continuously reconciled state, with explicit operational contracts and reproducible contributor processes—not a collection of one-off deployment commands.

## 1. Evidence reviewed

| Reference project | Primary source inspected | What the source establishes |
|---|---|---|
| Supabase | [Row Level Security guide](https://github.com/supabase/supabase/blob/master/apps/docs/content/guides/database/postgres/row-level-security.mdx) and [project README](https://github.com/supabase/supabase/blob/master/README.md) | Role-scoped policies, policy tests with pgTAP, correct denial assertions, indexing policy predicates, security-definer/search-path guidance, architecture composed from focused services |
| Temporal | [Architecture overview](https://github.com/temporalio/temporal/blob/main/docs/architecture/README.md) and [testing guide](https://github.com/temporalio/temporal/blob/main/docs/development/testing.md) | Durable workflow state, event history, deterministic workflow code, idempotent or non-retryable activities, fault injection, persistence call gates, isolated test namespaces |
| PostHog | [Monorepo layout](https://github.com/PostHog/posthog/blob/master/docs/internal/monorepo-layout.md) and [README](https://github.com/PostHog/posthog/blob/master/README.md) | Product vertical slices, import boundaries, product-owned services/packages/tests, shared packages only for genuinely shared consumers, explicit ownership-aware layout |
| Kubernetes | [Project README](https://github.com/kubernetes/kubernetes/blob/master/README.md) | Large-scale container orchestration, declarative operational abstractions, deployment/maintenance/scaling as system-level concerns, community governance |
| Cal.com | Not scored in this increment | A reproducible source document/code snapshot was not obtained in this pass. No claims are made about its current architecture. Revisit with a pinned repository revision before using it as an engineering benchmark. |

**Evidence limitation:** this is a focused review of named source documents, not a full code-level audit of the benchmark projects. Repository documentation describes intended architecture and practices; it does not prove every implementation conforms.

## 2. Transferable lessons and Avenize decisions

### A. Supabase — authorization as an executable contract

**Observed practices**
- Policies explicitly name the applicable database role.
- A denied write is not considered proven merely because it returns no rows; the test reads the exact targeted row afterwards and proves it is unchanged.
- Successful writes are proven with `RETURNING` and asserted values, not a statement that merely completes.
- RLS predicate columns should be indexed.
- Security-definer functions need a pinned empty `search_path`, schema-qualified object references, and deliberate EXECUTE grants.
- RLS policy tests should include both allowed members and denied non-members.

**Avenize decision: ADOPT**
- Make these mandatory assertions in the runtime tenant-security suite.
- Test the actual database role and JWT context, not only a privileged migration/test owner.
- For every denied UPDATE/DELETE, assert the targeted tenant-B row remains unchanged.
- For every permitted mutation, assert returned row identity and expected values.
- Inventory effective EXECUTE grants, including grants inherited from PUBLIC, and test each exposed function under anon/authenticated roles.
- Verify that later migrations do not re-grant access after a closure migration.

**Direct relevance:** Increment 2's runtime tenant triage demonstrated why effective privileges and actual-role invocation matter. The observed later blanket re-grant defeating a revoke is exactly the kind of migration-order regression that must be caught by final-state tests.

**Do not copy:** Supabase's platform-level role names, service architecture or helper functions blindly. Avenize must preserve its own canonical business-membership and authorization model.

### B. Temporal — retries, determinism and fault injection

**Observed practices**
- Durable workflow state is represented by append-only event history and can be reconstructed by replay.
- Workflow code is deterministic and avoids side effects; side-effecting activities must be idempotent or explicitly non-retryable.
- Tests can inject request faults before execution and response faults after execution, modeling the important case where a write succeeds but the caller loses the response.
- Persistence fault injection and call gates allow tests to force a specific interleaving and prove that the intended code path was reached.
- Test namespaces and generated test variables isolate concurrent tests.

**Avenize decision: ADAPT**
- Apply the workflow/activity separation principle to Avenize's existing `business_events`, webhooks, notifications and automation paths; do not introduce Temporal as a new runtime dependency by default.
- Every retried side effect must have a stable operation identity and a documented idempotency contract.
- Add fault tests for: failure before write, failure after write but before acknowledgement, retry after lost response, duplicate delivery, delayed delivery and process interruption.
- Add deterministic concurrency barriers to database tests rather than relying on timing sleeps.
- Require fault-injection tests to fail if the targeted fault hook is never reached.

**Direct relevance:** the journal-posting experiment must test simultaneous duplicate calls, conflicting key reuse and the response-lost-after-commit case. A normal sequential retry test alone is insufficient.

**Do not copy:** Temporal's cluster, workflow engine or event-sourcing architecture wholesale. Avenize should use its current canonical systems unless measured needs justify a dedicated durable workflow engine.

### C. PostHog — product ownership and modular boundaries

**Observed practices**
- Product capabilities are vertical slices that own backend, frontend, tests and product-specific services.
- Product internals should not be imported by other products.
- Shared packages are for actual multi-consumer code, not speculative future reuse.
- Tooling and runtime dependencies are distinguished; code that ships at runtime should not be misplaced as development-only tooling.
- Directory ownership enables path-scoped CI and code ownership.

**Avenize decision: ADAPT**
- Map each Avenize module to an explicit ownership boundary: domain logic, UI, database contract, authorization tests, and operational evidence.
- Keep cross-module calls behind documented canonical contracts (events/RPCs/shared domain services), not deep imports or duplicated business rules.
- Promote code to shared packages only when a second real consumer exists.
- Add selective CI ownership rules only after module boundaries are documented and stable.

**Direct relevance:** Avenize spans CRM, projects, finance, HR, inventory, knowledge, automations and AI. Clear module ownership can reduce accidental coupling without turning the monolith into premature microservices.

**Do not copy:** PostHog's Django/React stack or its monorepo layout literally. Avenize's technology stack and existing folder conventions remain authoritative.

### D. Kubernetes — reconcile declared state and operational reality

**Observed practices**
- Kubernetes is designed around managing containerized workloads across multiple hosts, including deployment, maintenance and scaling.
- Its project explicitly treats governance, contribution guidance and troubleshooting as part of the system's long-term operation.

**Avenize decision: DEFER / ADAPT selectively**
- Apply the general control-loop principle to release and infrastructure checks: compare declared configuration with observed Cloudflare deployment state, detect drift, and report actionable differences.
- Keep deployment configuration, worker identity, asset routing, security headers and release provenance under versioned, testable contracts.
- Do not add Kubernetes to Avenize's runtime. The current Cloudflare Worker/Static Assets deployment is the chosen production platform.

**Direct relevance:** Cloudflare is Avenize's authoritative production platform. Kubernetes is a source of operational design ideas, not a reason to migrate hosting platforms.

## 3. Avenize implementation backlog derived from the study

| Priority | Work item | Acceptance evidence | Decision |
|---|---|---|---|
| P0 | Effective database privilege inventory and migration-order regression | Enumerate PUBLIC/anon/authenticated/service_role effective EXECUTE grants; prove forbidden calls fail; prove later migrations cannot re-grant | ADOPT; reinforce Increment 2 |
| P0 | Tenant-denial integrity assertions | Every denied write paired with exact target-row unchanged assertion; allowed writes prove returned row values | ADOPT |
| P0 | Journal idempotency under lost response and concurrency | Two-session overlap, replay after commit-before-ack, conflicting payload contract, one balanced journal only | ADAPT; next database experiment |
| P1 | Event side-effect fault-injection suite | Before/after-commit failure, duplicate, reorder, retry, recovery, and hook-reached assertions | ADAPT |
| P1 | Module ownership and dependency map | Domain owner, canonical contract, allowed imports, test owner, selective CI plan | ADAPT |
| P2 | Cloudflare desired-vs-observed drift checks | Exact Worker/config/route/header comparison tied to commit SHA; no automatic production mutation | ADAPT |
| P3 | Benchmark Cal.com architecture from a pinned revision | Source-level evidence and explicit fit assessment | DEFER |

## 4. Non-negotiable adoption rules

1. **Problem first:** name the Avenize defect, risk or measured bottleneck before proposing a pattern.
2. **Preserve canonical systems:** no parallel event bus, permission engine, database, workflow engine or deployment platform without a written architecture decision.
3. **Proof over resemblance:** copying a benchmark pattern is not evidence of improvement.
4. **Negative controls:** tests must demonstrate that removing the guard or injecting the fault causes the expected failure.
5. **Exact provenance:** every result records repository, commit SHA, tree SHA, environment, command, output and test data identity.
6. **No self-certification:** implementation authors do not serve as the independent reviewer for sensitive changes.
7. **No production side effects from this study:** implementation proposals do not authorize production writes, migrations, deployments, DNS/routing changes, billing changes or payment transactions.

## 5. Increment 3 completion criteria

- [x] Inspect primary-source architecture/testing documents for multiple benchmark repositories.
- [x] Separate observed source facts from Avenize recommendations.
- [x] Map each transferable practice to an Avenize subsystem and concrete acceptance evidence.
- [x] Explicitly reject wholesale stack/platform copying.
- [ ] Obtain a pinned Cal.com source revision and complete its focused study.
- [ ] Have an independent reviewer challenge the recommendations.
- [ ] Convert approved P0/P1 items into implementation increments with exact baseline SHAs.

**Status:** Focused benchmark study delivered. Increment 3 is not fully certified until Cal.com is assessed and the recommendations receive independent challenge. No benchmark maturity level is awarded.
