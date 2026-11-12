# GPUI desktop accessibility and interaction gate

**Applies to:** `experiment/rust-gpui-desktop-foundation`  
**Status:** Partially implemented; not yet certified  
**Scope:** First interactive desktop vertical slice only

## Required behavior

- Every pointer-operable navigation item and action has an equivalent keyboard path.
- Tab and Shift+Tab follow the rendered navigation order; focus receives a visible border treatment and never disappears behind a panel.
- Enter and Space activate focused navigation destinations through the same state transition as mouse activation.
- Escape closes transient surfaces and restores focus to the trigger where appropriate.
- Navigation exposes its role, accessible name and selected/current state through the native accessibility tree.
- Loading, empty, error and stale-data states are meaningful text in the accessibility tree.
- No state is communicated by color alone.
- Text remains usable at increased system text scaling; contrast meets WCAG 2.2 AA for text and essential UI boundaries.
- Reduced-motion preferences are respected; essential information never depends on animation.
- Focus order follows task order, including after navigation and data refresh.

## First interactive slice contract

1. Stable navigation enum: Overview, Finance, Customers, Projects, People, Inventory.
2. Selected section is owned by the root view; rendering is a projection of that state.
3. Mouse activation and keyboard actions call the same state-transition function.
4. Selected state is visibly distinct and announced semantically.
5. Use deterministic fixtures only. No network client, credentials, cached personal data or write operations.
6. Add tests for navigation transitions and keyboard actions; perform manual focus-order and screen-reader checks.
7. Unknown section values fall back to Overview without panic or silent selection mismatch.

## Pinned GPUI 0.2.2 compatibility finding

The desktop manifest pins the published upstream `gpui = 0.2.2` package. The exact published package is not equivalent to current GPUI upstream source or similarly numbered community forks.

Inspection of the published 0.2.2 package shows:

- Its published `Cargo.toml` has no `accesskit` dependency.
- Its feature list has no accessibility feature.
- Its `StatefulInteractiveElement` API supports focus and pointer/keyboard interaction, but does not provide the later `.role()`, `.aria_label()`, `.aria_selected()` or `.on_a11y_action()` APIs.
- The 0.2.2 keymap source includes a `Keystroke::parse("space")` test, and its input source defines Enter and Space as keyboard activation buttons. This validates the Space token and the framework's keyboard-click concept; it does not substitute for a runtime test of this prototype.

Consequently, the currently pinned published package cannot provide the AccessKit semantics required by this gate through its public API. Adding the standalone `accesskit` crate to the app would not solve this: the pinned GPUI platform adapters are not wired to consume an application-built tree.

Evidence:
- [Published GPUI 0.2.2 Cargo manifest](https://docs.rs/crate/gpui/0.2.2/source/Cargo.toml.orig)
- [Published GPUI 0.2.2 feature list](https://docs.rs/crate/gpui/0.2.2/features)
- [Published GPUI 0.2.2 interactive/input source](https://docs.rs/crate/gpui/0.2.2/source/src/interactive.rs)
- [Published GPUI 0.2.2 keymap source](https://docs.rs/crate/gpui/0.2.2/source/src/keymap.rs)

## Framework decision gate

Before investing in more desktop UI, run a small isolated compatibility spike and choose one path:

1. **Pinned upstream source revision:** use a specific Zed GPUI Git revision that includes AccessKit integration, then verify that the matching platform crates and APIs build on Windows, macOS and Linux.
2. **Maintained GPUI fork:** evaluate a community package that provides the required AccessKit semantics, platform adapters and test coverage. Treat it as a distinct dependency and supply-chain decision; do not assume package-version equivalence.
3. **Alternative native host:** if neither path is stable and supportable, compare Tauri or another native host while keeping the Rust core independent.

Do not silently change the dependency or mix API examples from different GPUI packages. Record the exact package name, source, revision, platform adapters, accessibility feature flags, license and build matrix before adopting it.

## Platform verification matrix

Before calling the slice complete, test keyboard-only operation and at least one screen reader on each supported OS. Record OS version, screen reader, framework revision, tested flows and known gaps.

| Platform | Required manual verification |
|---|---|
| Windows | Keyboard traversal, visible focus, screen-reader names/roles/states |
| macOS | Keyboard traversal, VoiceOver announcements, focus restoration |
| Linux | Keyboard traversal, available screen-reader integration and semantic tree |

An AccessKit tree existing is not proof that an application is usable with assistive technology.

## Security boundary

Do not add an authenticated data client until the server contract, token storage, tenant scoping, revocation and read-only permissions are independently reviewed. No production credentials, Supabase service-role access, ledger writes or payment actions belong in this prototype.

## Current certification status

- Static shell: present.
- Mouse navigation: implemented in the prototype; runtime not verified.
- Tab and Shift+Tab focus traversal: implemented in the prototype; runtime not verified.
- Enter and Space activation: implemented in the prototype; runtime not verified.
- Screen-reader semantics: blocked by the currently pinned published GPUI 0.2.2 package.
- Screen-reader verification: not run.
- Cross-platform verification: not run.
- Rust compile/test: blocked by unavailable Rust toolchain locally and GitHub Actions jobs completing with `runner_id: 0` and zero steps.

This is a release gate, not a claim of completed accessibility.
