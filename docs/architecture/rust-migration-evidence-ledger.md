# Avenize Rust Migration Evidence Ledger

This ledger is the source of truth for migration status. A status may advance only when the evidence required by the Rust Migration Standard is attached to the exact commit being certified.

## Status definitions

- **Proposed:** scope and rationale recorded; implementation not started.
- **Implementing:** code or integration work is in progress.
- **Integrated:** called by the intended application/platform, but acceptance evidence is incomplete.
- **Verified:** required automated checks and compatibility tests pass on the exact commit.
- **Certified:** verified plus independent review, security/data-boundary review and owner acceptance.
- **Blocked:** a named dependency or failed gate prevents progress.

## Active migrations

| ID | Capability | Stage | Status | Owner | Evidence / next gate |
|---|---|---:|---|---|---|
| RUST-001 | Platform-neutral money primitives | 2 | Implementing | Rust core | avenize-core::Money; checked add/subtract and currency/overflow tests. Requires green workspace CI and parity vectors before certification. |
| RUST-002 | Canonical workspace section contract | 2 | Implementing | Rust core | Strict parser and canonical order in avenize-core; mobile adapter derives its list from WorkspaceSection::ALL. Requires green workspace CI and cross-client contract vectors. |
| RUST-003 | Mobile bridge foundation | 2 | Implementing | Mobile bridge | avenize-mobile-bridge uses core types, maps typed errors, and encapsulates MobileMoney fields behind validated construction and read-only accessors. UniFFI adapter is deliberately not yet added. |
| RUST-004 | UniFFI Kotlin/Swift adapter proof | 3 | Proposed | Mobile platform | Blocked on RUST-001–003 quality gate; next: isolated adapter prototype, pinned generator/runtime, deterministic binding generation and Kotlin/Swift compile checks. |
| RUST-005 | GPUI desktop shared-core integration | 4 | Proposed | Desktop | Existing six-section GPUI workspace must be preserved. Requires Windows-target compile/test evidence. |

## Evidence policy

For each status change, record the exact commit SHA, CI run URL and conclusion, toolchain version, commands executed, test totals, independent reviewer, unresolved risks and rollback/fallback path. A skipped, queued, cancelled, missing or infrastructure-failed job is not a pass.

## Current certification snapshot

- Branch: work/rust-mobile-shared-core-foundation
- Core toolchain: Rust 1.95.0
- Latest implementation commit: 3646d4c87e1952a35fa351172810637e5714ca69 (MobileMoney invariant encapsulation and accessor contract test).
- Latest push-event workflow lookup returned no runs for that exact commit; no fresh CI evidence is available.
- Earlier Rust core run failed at cargo fmt --all -- --check; Clippy and tests were skipped. The reported formatting discrepancy was corrected in later commits, but formatting, Clippy and tests remain uncertified.
- PR #727 remains draft and unmerged. No production deployment or release is authorized by this ledger.

Update this snapshot only from fresh CI evidence. Do not infer a pass from source inspection or a successful metadata-only check.
