# Avenize polyglot runtime rollout

## Why more than one runtime

Avenize should use a specialised runtime only when it creates a measured advantage in latency, throughput, memory, resilience, or developer safety. Do not rewrite the React/TypeScript application or introduce a second source of truth.

## Runtime responsibilities

| Runtime | Intended responsibility | Authority boundary |
| --- | --- | --- |
| TypeScript on Cloudflare Workers | Public HTTP ingress, routing, edge caching, request validation and integration orchestration | Never bypass server-side tenant authorization |
| Cloudflare Durable Objects | Per-tenant or per-session coordination, ordering, short-lived coordination state | Not a replacement for the PostgreSQL business ledger |
| Rust | Portable, deterministic domain calculations; native/mobile shared core; selected WASM modules after benchmark proof | No credentials, network authorization, or privileged database writes in the shared core |
| Erlang/OTP | Supervised long-lived processes, transient realtime sessions, connection fan-out and fault isolation | Ephemeral coordination only; never authoritative business records |
| PostgreSQL/Supabase | Business entities, identity-linked ownership, permissions, finance, payroll, audit and durable transactions | Authoritative record store |
| R2/object storage | Documents, media and generated exports | Metadata and authorization remain in the relational control plane |
| Vector/graph stores | Add only when semantic retrieval or relationship traversal benchmarks justify them | Derived/indexed views, not the system of record |

## Rust status

The platform-neutral Rust core and mobile bridge from draft PR #727 have been ported onto this current-main implementation branch as a dependency-free workspace. They provide checked money arithmetic, stable workspace identifiers, strict mobile-key parsing and explicit overflow/currency errors. The original PR #727 remains a separate draft on its older Rust workspace base; it should not be merged independently after this port. The new PR CI runs formatting, Clippy and locked workspace tests. Native iOS/Android bindings and WASM compilation remain later gates. Do not claim a production Rust runtime or WASM acceleration until those checks pass and a real workload benchmark shows a gain.

## Erlang/OTP status

The isolated `runtime/beam` service now includes:

- OTP application and supervision tree.
- Monitored ephemeral session registry.
- Dead-process cleanup through monitor messages.
- Health and readiness HTTP endpoints.
- EUnit lifecycle and validation tests.
- Multi-stage container image definition.

This is a runnable prototype, not a deployed production service. Before it handles real sessions, add authenticated Worker-to-BEAM transport, tenant-bound session identifiers, rate limits, backpressure, reconnect semantics, telemetry, graceful rollout, and load tests. Do not put business data or authorization decisions in its process-local ETS registry.

## Deployment route

Cloudflare Containers can run the Erlang Linux runtime behind a Worker and Durable Object. Cloudflare documents Containers as requiring a Workers Paid plan. This programme does not upgrade a plan, change billing, or assume the feature is enabled. If the account already has the entitlement, validate a separate staging Worker and isolated container image. If not, keep the Docker image buildable and choose an approved no-cost host rather than weakening the architecture.

## Performance proof

For each candidate runtime, capture the same representative workload and device/region:

- p50, p95 and p99 request latency.
- Throughput and concurrency at fixed CPU/memory budgets.
- Memory high-water mark and cold-start time.
- Failure recovery and process restart behaviour.
- Cost per 1,000 successful operations.
- Data consistency and tenant-isolation regression results.

Adopt a runtime only if the measured improvement is material and operational cost is acceptable. Keep a TypeScript fallback where a specialised runtime is not available.

## Release gates

1. Reproducible local build and test.
2. Security review of every ingress and inter-service identity boundary.
3. Load, soak, chaos and restart tests.
4. Exact-image digest and source SHA provenance.
5. Isolated staging deployment.
6. Independent review.
7. Explicit production approval.
