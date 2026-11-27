# avenize-core

Platform-neutral Rust primitives for Avenize clients.

This crate is intentionally small and dependency-free at the start. It must not contain UI code, network credentials, database access or privileged authorisation decisions.

## Current primitive

- `Money`: integer minor units plus a currency code; checked addition rejects mixed currencies and overflow.

The currency-code constructor validates only a three-letter uppercase shape. It does not validate ISO 4217 membership or implement FX, rounding, tax or payment semantics.

## Local verification

```sh
cargo fmt --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
```
