# Avenize Rust Migration Standard

**Status:** Active engineering standard  
**Applies to:** Rust workspace crates, generated language bindings, web/mobile/desktop integrations, and any migration that replaces existing TypeScript or platform-native behaviour.

## 1. Objective and governing principle

Adopt Rust incrementally as Avenize's shared domain and systems foundation. Do not rewrite the product wholesale. Existing React/TypeScript web surfaces, Capacitor mobile shells, Cloudflare Workers and Supabase remain in service unless a separately reviewed migration proves a better replacement.

A migration is complete only when the capability is integrated, behaviourally compatible, independently verified and supported by recorded evidence. Source code existing in a branch is not certification.

## 2. Architecture boundaries

- Rust owns reusable deterministic domain logic where cross-platform reuse, correctness or measured performance justifies it.
- UI, navigation rendering, accessibility presentation and platform lifecycle remain with the relevant platform.
- Cloudflare and Supabase remain authoritative for identity, tenant isolation, permissions, persisted business records, payments and privileged state transitions.
- Client-side Rust must never become an authorization authority or hold service-role credentials.
- FFI crates are adapters. Keep FFI annotations, generated code and platform dependencies out of the platform-neutral domain core.
- Do not introduce a second backend merely to use Rust.

## 3. Staged migration gates

### Stage 0 — Inventory and governance
Record current implementation, ownership, dependencies, callers, data boundaries, compatibility requirements, rollback path and acceptance tests before moving a capability.

**Exit evidence:** reviewed architecture record and migration entry in the evidence ledger.

### Stage 1 — Rust engineering foundation
Pin the toolchain; commit Cargo.lock; require formatting, Clippy with warnings denied, workspace tests, dependency review and reproducible locked builds. Keep unsafe Rust forbidden by default. Any exception requires a narrowly scoped safety case and independent review.

**Exit evidence:** successful CI run on the exact commit, toolchain versions and test results.

### Stage 2 — Shared domain contracts
Move bounded, deterministic domain behaviour into small, platform-neutral crates. Validate untrusted inputs explicitly; use checked arithmetic; model errors; document units, currency and invariants. Preserve old behaviour where compatibility is required, but use strict parsers at persistence and trust boundaries.

**Exit evidence:** unit, boundary, property and regression tests plus parity vectors against the existing implementation.

### Stage 3 — Cross-language interoperability
Introduce UniFFI or another FFI only behind an isolated adapter. Pin generator/runtime versions, generate bindings from source, and verify generated output is reproducible. Test Kotlin and Swift error mapping, ownership/lifetimes and API compatibility. Evaluate WebAssembly separately for browser use; do not assume FFI and WASM share identical constraints.

**Exit evidence:** checked-in or reproducibly generated bindings, Android/iOS compile tests and cross-language contract tests.

### Stage 4 — Platform integration
Integrate one real, low-risk capability at a time. Preserve Capacitor startup and existing app flows until native bridge integration is proven. Reuse the shared contracts in GPUI desktop without replacing its existing workspace. Provide a safe fallback and observable failure behaviour.

**Exit evidence:** platform build, integration tests, accessibility checks and regression suite on each supported target.

### Stage 5 — Domain-by-domain migration
Prioritise capabilities by reuse, correctness risk, performance evidence and business value—not by line count or Rust adoption percentage. Migrate one bounded capability at a time. Remove the old implementation only after parity, caller migration and rollback readiness are demonstrated.

**Exit evidence:** parity report, caller inventory, security review, performance comparison where relevant, and approved deprecation record.

### Stage 6 — Platform maturity
Verify supported device/OS matrices, packaging, crash diagnostics, resource usage, accessibility, release automation and operational support. Store submissions and production deployment remain separate approval-controlled activities.

**Exit evidence:** target-specific release certification and explicit owner approval for release actions.

## 4. Mandatory quality controls

Every Rust crate and migration must satisfy applicable controls:

- Correctness: unit, integration, regression and boundary tests; property tests for arithmetic/parsers/state transitions where useful.
- Safety: `unsafe_code = "forbid"` by default; no panics on untrusted inputs; checked arithmetic for business values.
- Errors: explicit typed errors at domain and FFI boundaries; no silent trust-boundary fallback.
- Compatibility: stable machine identifiers, versioned public contracts and cross-language test vectors.
- Security: dependency review, secret scanning, no credentials in clients, server-authoritative authorization and tenant isolation.
- Reproducibility: pinned toolchain, committed lockfile, locked CI commands and deterministic binding generation.
- Maintainability: focused crates, documented public APIs, minimal dependencies and clear ownership.
- Performance: benchmark before claiming improvement; avoid speculative rewrites.
- Accessibility: preserve platform semantics, keyboard/screen-reader behaviour and user settings.
- Data integrity: no direct client authority over ledger writes, billing, payment execution or privileged state.

## 5. Required migration record

Each migration record must include:

1. Capability and business purpose.
2. Current implementation and all known callers.
3. Rust crate/API ownership and dependency impact.
4. Data classification and security/tenant boundaries.
5. Compatibility contract and test vectors.
6. Platform targets and fallback/rollback plan.
7. CI run, commit SHA, toolchain and test evidence.
8. Independent reviewer and unresolved risks.
9. Status: proposed, implementing, integrated, verified, certified or blocked.

## 6. CI acceptance policy

A migration cannot be marked verified unless the exact head commit passes the required checks. A queued, skipped, cancelled, missing or infrastructure-failed job is not a pass. CI must not weaken checks to make a migration green. Paid runners, billing changes, production secrets and production configuration changes require explicit approval.

Core checks: workspace metadata with `--locked`, `cargo fmt --all -- --check`, `cargo clippy --workspace --all-targets -- -D warnings`, and `cargo test --workspace --locked`. Platform-specific crates must add their target build and tests.

## 7. Explicit non-goals

- No wholesale TypeScript-to-Rust rewrite.
- No forced Rust adoption for UI-only or low-value code.
- No removal of Capacitor before native parity and release readiness.
- No migration of backend authority into clients.
- No UniFFI dependency or generated bindings before a reproducible proof.
- No production deployment, database migration, payment operation, main-branch merge or store release without separate approval.
