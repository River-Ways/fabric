# Avenize Desktop — GPUI prototype

This is an isolated desktop-rendering experiment. It is not connected to production and is not part of the web/mobile release pipeline.

## Current scope

- Native GPUI window and static Avenize command-centre shell.
- Obsidian / electric-lime visual direction.
- Overview navigation and business metric placeholders.
- Explicit preview state: no live records, authentication, network requests or write actions.

## Toolchain

Requires Rust 1.95 or newer. The prototype uses the community-maintained GPUI Community Edition packages `gpui-ce = 0.2.2` and `gpui_ce_platform = 0.1.0`, pinned as a matched pair. This is not the original Zed `gpui` package. GPUI-CE is pre-1.0 and can introduce breaking changes, so direct dependencies are pinned and must be upgraded deliberately.

## Build

From this directory:

```sh
cargo fmt --check
cargo check
cargo run
```

Linux builds need the GPUI platform dependencies for Wayland/X11. macOS builds require Xcode command-line tools. Windows uses the Win32 platform backend.

## Next gates

1. Generate and commit the resolved Cargo.lock from a verified toolchain.
2. Compile on Windows, macOS and Linux.
3. Verify keyboard navigation and AccessKit accessibility semantics.
4. Replace static placeholders only after an authenticated read-only API contract is approved.
5. Benchmark the same Avenize overview workload against the current React client.

Do not add production credentials, Supabase service-role access, payment writes or privileged tenant operations to this client.
