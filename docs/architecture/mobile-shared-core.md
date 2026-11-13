# Avenize mobile shared-core integration

**Status:** Foundation milestone in progress; no native binding has been generated or integrated yet.  
**Scope:** Reuse the Rust domain core from the existing Android and iOS clients without disrupting the current Capacitor release path.

## Decision

Keep the current React 19 + TypeScript + Capacitor 8 mobile application operational. Introduce a platform-neutral Rust domain layer incrementally, then expose only selected pure domain operations to Swift and Kotlin through a generated FFI boundary.

The shared core is not a second backend. Cloudflare Workers and Supabase/PostgreSQL remain authoritative for authentication, tenant isolation, permissions, financial records, payments and all business transactions.

## Current repository facts

- Android entry point: `android/app/src/main/java/com/avenize/app/MainActivity.java`, currently a minimal Capacitor `BridgeActivity`.
- iOS entry point: `ios/App/App/AppDelegate.swift`, currently a standard Capacitor app delegate.
- iOS plugin dependencies are managed by Capacitor's generated Swift Package Manager package at `ios/App/CapApp-SPM/Package.swift`. Do not hand-edit this generated file.
- The Rust workspace contains `crates/avenize-core`; it currently provides checked `Money` arithmetic and stable workspace navigation identifiers.
- The core is dependency-free and forbids unsafe Rust in its own source.

## Shared contract

`WorkspaceSection` is the canonical platform-neutral workspace destination contract:

| Stable key | Display label |
| --- | --- |
| `overview` | Overview |
| `finance` | Finance |
| `customers` | Customers |
| `projects` | Projects |
| `people` | People |
| `inventory` | Inventory |

Clients must persist and exchange stable keys, not display labels. UI rendering, routing, accessibility, localisation and navigation state remain platform responsibilities. `DesktopSection` remains a compatibility alias while the desktop prototype migrates.

## Binding strategy

The intended next step is a dedicated `avenize-mobile-bridge` crate using UniFFI 0.32.2 as the current candidate pin. UniFFI supports generated Kotlin and Swift bindings, but remains pre-1.0; pin the complete toolchain and prove generation/build compatibility before adopting it. Keep FFI-specific annotations and generated code out of `avenize-core`.

Initial bridge surface should be deliberately small and value-oriented:

- parse and return stable workspace section keys;
- construct and inspect validated money values;
- perform checked same-currency addition/subtraction;
- return explicit, serialisable error cases.

Do not expose raw pointers, arbitrary callbacks, database clients, HTTP clients, auth tokens, service-role credentials, tenant membership checks, privileged mutations, payment execution or server state transitions.

## Platform integration sequence

1. **Shared contract — current milestone:** make workspace identifiers platform-neutral, preserve desktop source compatibility, document boundaries, and run Rust core CI on the isolated integration branch.
2. **FFI proof:** add the adapter crate, generate Swift and Kotlin bindings from the same pinned Rust API, and test the generated APIs with representative valid/invalid values.
3. **Android proof:** package the Rust library for supported Android ABIs, consume the generated Kotlin API, and add JVM/instrumentation tests. Keep `MainActivity` and Capacitor boot unchanged until the bridge is proven.
4. **iOS proof:** build Rust static/dynamic artifacts for supported iOS simulator/device targets, integrate generated Swift bindings without editing Capacitor-generated package files, and add XCTest coverage.
5. **Parity and adoption:** call the shared core from one non-critical, deterministic feature on both platforms; compare outputs and errors against the TypeScript contract.
6. **Incremental migration:** move only domain logic with demonstrated reuse value. Keep platform UI and native capabilities in Swift/Kotlin or existing Capacitor plugins.
7. **Retirement decision:** do not replace Capacitor or claim native parity until every required workflow, accessibility path, offline rule, device capability, store build and release process has independently passed.

## Verification gates

- Rust: format, Clippy with warnings denied, unit tests and cross-compilation for each supported target.
- Bindings: generated artifacts reproducible from pinned tool versions; no hand-edited generated files; API compatibility checks.
- Android: debug build, unit tests, instrumentation tests and ABI coverage.
- iOS: simulator build, device build, XCTest and supported deployment-target coverage.
- Contract parity: identical outputs and error semantics for the same test vectors on Rust, Kotlin and Swift.
- Security: no privileged credentials or authority in client code; no change to backend authorization; no sensitive data in logs or test fixtures.
- Product: no regressions in Capacitor startup, routing, deep links, push notifications, authentication, accessibility or app-store packaging.

## Non-goals and release controls

- No immediate React Native, SwiftUI or Jetpack Compose rewrite.
- No GPUI mobile renderer.
- No removal of Capacitor in this milestone.
- No production writes, database migrations, deploys, merges to `main`, signed store releases or payment operations.
- No performance or native-parity claims without device-level evidence.

## Current limitation

This milestone establishes the shared contract and CI path only. It does not yet prove UniFFI generation, Android/iOS linking, runtime execution on devices or store readiness. Those remain explicit release gates.
