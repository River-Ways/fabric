# avenize-core

Platform-neutral Rust primitives and stable domain contracts shared by Avenize clients.

This crate must not contain UI code, network credentials, database access or privileged authorisation decisions. Cloudflare/Supabase services remain authoritative for identity, tenant access, permissions and business transactions.

## Current shared contracts

- `Money`: integer minor units plus a currency code; checked addition and subtraction reject mixed currencies and integer overflow.
- `WorkspaceSection`: stable, platform-neutral workspace destinations and machine keys for Overview, Finance, Customers, Projects, People and Inventory. Display labels are not persistence keys.
- `DesktopSection`: temporary backwards-compatible type alias for the existing GPUI desktop client. New clients should use `WorkspaceSection`.
- `avenize-mobile-bridge`: a dependency-light, tested mobile-facing value contract for strict workspace-key parsing and checked money arithmetic. It is not yet an FFI binding; UniFFI integration remains a separate verification gate.

The currency-code constructor validates only a three-letter uppercase shape. It does not validate ISO 4217 membership or implement FX, rounding, tax or payment semantics.

## Mobile integration boundary

The existing Capacitor application remains the production mobile shell. This crate is the future shared domain layer; it does not replace React screens, Capacitor plugins or native lifecycle handling.

The next binding milestone is a dedicated, narrowly scoped UniFFI adapter crate for Swift and Kotlin. Binding APIs must expose value-oriented domain operations only. They must never expose credentials, database clients, tenant authorization decisions, privileged mutations or payment execution. Do not add a native dependency to the iOS project or Android app until generated bindings and both platform builds are verified in CI.

See [the mobile shared-core integration decision](../../docs/architecture/mobile-shared-core.md).

## Local verification

```sh
cargo fmt --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
```
