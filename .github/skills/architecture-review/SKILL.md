---
name: architecture-review
description: Review changes against Avenize architecture, contracts and operational constraints.
---

Map modules, owners, callers, stores, events, API/schema contracts, permissions and runtime boundaries. Read existing patterns and decisions first. Evaluate cohesion, coupling, source-of-truth ownership, compatibility, failure isolation, idempotency, concurrency, observability, performance and operational complexity. Prefer incremental contract-preserving changes. Flag duplicate state, bypassed domain services, frontend-authoritative pricing/permissions and provider assumptions leaking into domain logic. Deliver context, options, decision, trade-offs, affected contracts, rollout/test plan and unresolved risks.