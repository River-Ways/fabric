# Avenize Desktop — GPUI prototype

This is an isolated native desktop-rendering experiment. It is not connected to production and is not part of the web/mobile release pipeline.

## Current scope

- Native GPUI window with a six-section Avenize workspace shell.
- Obsidian / electric-lime visual direction.
- Keyboard-focusable primary navigation with Tab, Shift+Tab, Enter and Space activation.
- Distinct illustrative workspace surfaces for Overview, Finance, Customers, Projects, People and Inventory.
- Section-specific metric labels, attention lists and workspace-detail content.
- Explicit preview boundary: no live business records, authentication, network requests or write actions.

The workspace panels are information architecture and interface scaffolding, not operational modules. They do not load records, calculate business metrics, perform approvals or execute transactions.

## Toolchain

Requires Rust 1.95 or newer. The prototype uses the community-maintained GPUI Community Edition packages `gpui-ce = 0.2.2` and `gpui_ce_platform = 0.1.0`, pinned as a matched pair. This is not the original Zed `gpui` package. GPUI-CE is pre-1.0 and can introduce breaking changes, so direct dependencies are pinned and must be upgraded deliberately.

## Build and verify

From this directory:

```sh
cargo fmt --check
cargo test
cargo clippy --all-targets -- -D warnings
cargo check
cargo run
```

Linux builds need the GPUI platform dependencies for Wayland/X11. macOS builds require Xcode command-line tools. Windows uses the Win32 platform backend.

## Release gates still open

1. Generate, review and commit the resolved `Cargo.lock` using the supported Rust toolchain.
2. Complete the owner-only Windows x64 self-hosted CI run for formatting, tests, Clippy and compilation; preserve and review its generated lockfile.
3. Compile and smoke-test on Windows, macOS and Linux.
4. Verify keyboard navigation and AccessKit accessibility semantics in a running application.
5. Validate layout behavior at supported window sizes and display scaling settings.
6. Replace illustrative placeholders only after an authenticated, tenant-scoped, read-only API contract is approved.
7. Benchmark the same Avenize overview workload against the current React client.

Do not add production credentials, Supabase service-role access, payment writes or privileged tenant operations to this client.
