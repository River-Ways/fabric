# Avenize Rust and multi-platform architecture

**Status:** Proposed; foundational workspace created on an isolated experiment branch  
**Decision scope:** Desktop, mobile, shared application logic and web continuity  
**Production status:** No deployment, migration, merge or production change is authorised by this document

## Executive decision

Move toward a Rust-first shared application core, but do not rewrite the existing product wholesale.

- **Web:** retain the existing React + TypeScript + Vite application.
- **Desktop:** evaluate GPUI as the primary native renderer through a vertical-slice prototype. Compare it with Tauri and Electron using the same workload before selecting a production host.
- **Mobile:** keep the current Capacitor applications operational while evaluating native iOS/Android presentation backed by shared Rust domain logic. GPUI is not assumed to be the mobile renderer.
- **Shared core:** introduce small, platform-neutral Rust crates only for logic that benefits from reuse, stronger type boundaries, performance or offline operation.
- **Cloud:** Cloudflare Workers and Supabase/PostgreSQL remain authoritative for identity, tenant membership, permissions, ledger writes and business transactions.

## Why this direction

Avenize is a business operating system, not a chat client. The most valuable reuse is not identical pixels on every platform; it is consistent business semantics, security boundaries, synchronisation contracts and reliable workflows.

Rust can provide a shared implementation for carefully selected domain primitives and local processing. GPUI can provide a native desktop renderer. Neither technology automatically makes an application faster: performance, memory, startup, accessibility and maintainability must be measured on representative hardware.

## Current repository baseline

The initial read-only inspection of the repository found:

- React 19, TypeScript, Vite 8 and Tailwind CSS 4.
- Capacitor 8 with Android and iOS shells.
- Cloudflare Worker deployment configuration.
- No existing Cargo workspace or GPUI desktop project in the inspected main tree.

The current mobile applications are therefore web-rendered Capacitor clients, not native React Native applications.

## Target architecture

### 1. Web client

Continue the existing React application. Keep web routes, marketing surfaces, accessibility work and Cloudflare deployment independent of the native-client experiment.

### 2. Rust application core

Use platform-neutral crates for explicitly selected capabilities:

- deterministic calculations and validation;
- local data transformations and indexing;
- offline queue mechanics and conflict metadata;
- shared domain value types;
- portable business rules that can be tested independently.

Do not move privileged authorisation, tenant isolation, payment settlement, ledger state transitions or secret-bearing integrations into an untrusted client. The server remains authoritative.

### 3. Desktop client

Prototype GPUI as a native desktop shell. The first vertical slice should contain:

1. application startup and session boundary;
2. navigation and workspace shell;
3. read-only business command-centre view;
4. loading, empty, error and stale-data states;
5. accessible keyboard navigation;
6. explicit sign-out and local-data clearing.

The prototype must use a least-privilege read-only API contract and must not embed service-role keys or other privileged credentials.

### 4. Mobile clients

Do not remove Capacitor until native replacements demonstrate feature parity and release readiness. Evaluate SwiftUI on iOS and Kotlin/Jetpack Compose on Android, with Rust FFI (for example UniFFI) only where a shared core has demonstrated value.

### 5. Cloud and synchronisation

Cloudflare and Supabase remain the existing cloud foundation. Offline support requires explicit decisions for cache classification, encryption, expiry, conflict handling, revocation, device logout and sensitive-data exclusion. Never queue a financial transaction for later posting without server-side idempotency and explicit user confirmation.

## Initial Rust workspace

The workspace starts with a dependency-free `avenize-core` crate. Its first primitive is a checked `Money` value:

- amount stored in integer minor units;
- currency code carried with every value;
- mixed-currency addition rejected;
- integer overflow rejected;
- no implicit FX conversion, rounding, tax or payment semantics.

The currency-code check validates only the three-letter uppercase shape. It does not claim to validate ISO 4217 membership; the authoritative supported-currency catalogue remains external.

## Benchmark protocol and decision gates

Capture a reproducible baseline for the existing desktop web client before comparing implementations. Use the same hardware, OS, screen size, network conditions, account, tenant data, route and workload.

Measure:

- cold and warm startup time;
- idle and peak resident memory;
- CPU at idle and during representative work;
- p50/p95 interaction latency;
- scrolling and large-table responsiveness;
- package / installer size;
- battery impact on mobile;
- accessibility and keyboard coverage;
- crash-free sessions and recovery behaviour.

Proposed gates (targets, not current measurements):

- at least 25% faster cold startup;
- at least 30% lower idle desktop memory;
- at least 20% better p95 interaction latency;
- no loss of critical workflows, accessibility or security;
- no regression in web release reliability.

If GPUI cannot meet product accessibility, internationalisation, charting, table, rich-text, windowing or maintenance requirements, retain the web-based desktop option rather than forcing a rewrite.

## Explicit non-goals

- No immediate rewrite of all React screens.
- No removal of Capacitor today.
- No Electron adoption by default.
- No assumption that GPUI is ready for mobile.
- No duplicate backend or second source of truth.
- No production database writes, migrations, deployment, merges or release promotion as part of the prototype.
- No claims of performance improvement until benchmark evidence exists.

## Next implementation sequence

1. Compile and test the Rust workspace in a reproducible environment.
2. Add CI checks for `cargo fmt --check`, `cargo clippy -- -D warnings` and `cargo test`.
3. Build a GPUI shell prototype in an isolated desktop package.
4. Connect it to a mock read-only data contract, then a least-privilege authenticated read API.
5. Benchmark against the current Avenize web client.
6. Decide whether to continue GPUI, compare Tauri/Electron, or stop the native desktop experiment.
7. Only after the desktop decision, scope native mobile and Rust FFI.

## Security and release constraints

All authentication and authorisation decisions remain server-enforced. Tokens must use platform secure storage; logs must redact PII and credentials; local caches must have explicit data classifications and deletion rules. The experiment must not alter the Cloudflare Worker, Supabase schema, payment paths, production configuration or existing app release process.


## GPUI framework constraints confirmed during implementation

The initial desktop prototype pins the published upstream crate versions `gpui = 0.2.2` and `gpui_platform = 0.1.0`. GPUI is pre-1.0 and upstream explicitly warns that breaking API changes may occur. Treat upgrades as deliberate engineering changes, not routine dependency bumps.

GPUI owns its rendering and layout system; it is not a wrapper around native platform widgets. Accessibility is exposed through AccessKit, but custom controls still need explicit accessible semantics, keyboard behavior and testing. The prototype therefore begins with static, read-only surfaces and must not be considered accessible or production-ready until those checks exist.

The prototype uses the upstream application/window/render model and is intentionally limited to Windows compilation as the first desktop gate. Linux and macOS need separate build validation and platform dependency setup before any cross-platform claim.

The current GPUI package is pinned for reproducibility, but a resolved desktop `Cargo.lock` has not yet been generated because no Rust toolchain runner has been available. The desktop package must not be merged into a release path until the lockfile is generated, committed and the compile/test gates pass.
