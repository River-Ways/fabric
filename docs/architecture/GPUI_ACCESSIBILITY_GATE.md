# GPUI desktop accessibility and interaction gate

**Applies to:** `experiment/rust-gpui-desktop-foundation`  
**Status:** Semantic API wired in code; runtime and assistive-technology certification outstanding  
**Scope:** First interactive desktop vertical slice only

## Required behavior

- Every pointer-operable navigation item and action has an equivalent keyboard path.
- Tab and Shift+Tab follow the rendered navigation order; keyboard focus has a visible focus-visible treatment.
- Enter and Space activate focused navigation destinations through the same state transition as mouse activation.
- Escape closes transient surfaces and restores focus to the trigger where appropriate.
- Navigation and main content expose meaningful landmark roles and names.
- Every navigation control exposes a button role, stable ID, accessible name and a description identifying the current section.
- The page title is exposed as a level-one heading.
- Key metrics are exposed as a named group; the attention panel is a named region with a labelled list and list items.
- Loading, empty, error and stale-data states are meaningful text in the accessibility tree.
- No state is communicated by color alone.
- Text remains usable at increased system text scaling; contrast meets WCAG 2.2 AA for text and essential UI boundaries.
- Reduced-motion preferences are respected; essential information never depends on animation.
- Focus order follows task order, including after navigation and data refresh.

## First interactive slice contract

1. Stable navigation enum: Overview, Finance, Customers, Projects, People, Inventory.
2. Selected section is owned by the root view; rendering is a projection of that state.
3. Mouse activation, Enter/Space keyboard activation and accessibility activation use GPUI's single `on_click` path and call the same state-transition function.
4. Selected state is visible and is identified in the selected navigation button's accessible description.
5. Use deterministic fixtures only. No network client, credentials, cached personal data or write operations.
6. Add tests for navigation transitions and keyboard actions; perform manual focus-order and screen-reader checks.
7. Unknown section values fall back to Overview without panic or silent selection mismatch.

## Framework selection: GPUI Community Edition

The prototype now uses the separately published GPUI Community Edition crates, not the original Zed crates:

- Rust import `gpui` resolves to package `gpui-ce = 0.2.2`.
- Rust import `gpui_platform` resolves to package `gpui_ce_platform = 0.1.0`.
- The GPUI-CE 0.2.2 published package depends on and re-exports AccessKit.
- The matching platform package depends on GPUI-CE 0.2.2 and the platform-specific AccessKit adapters.
- The exact GPUI-CE 0.2.2 `StatefulInteractiveElement` API documents `.role()`, `.aria_label()`, `.aria_description()`, `.on_a11y_action()`, and `.focus_visible()`.
- GPUI's accessibility guide states that an element needs both a stable ID and a non-generic role to appear in the accessibility tree. It also states that `.on_click()` registers an AccessKit Click action.

The Avenize shell now adds a named Navigation landmark, named Main landmark, level-one page heading, and individually named navigation buttons. The buttons share one GPUI `on_click` state-transition path for pointer, Enter/Space keyboard, and accessibility activation. GPUI's click handler also registers the AccessKit Click action; no duplicate key-down activation handler is installed.

This is semantic API integration, not a screen-reader certification. The accessibility tree must still be inspected at runtime on each supported platform.

Evidence:
- [GPUI-CE 0.2.2 package and AccessKit dependency](https://docs.rs/crate/gpui-ce/0.2.2)
- [GPUI-CE 0.2.2 accessibility guide](https://docs.rs/gpui-ce/0.2.2/gpui/_accessibility/index.html)
- [GPUI-CE 0.2.2 Stateful API](https://docs.rs/gpui-ce/0.2.2/gpui/struct.Stateful.html)
- [GPUI-CE platform crate 0.1.0 and matching core dependency](https://docs.rs/crate/gpui_ce_platform/0.1.0)
- [AccessKit 0.24 Role definitions](https://docs.rs/accesskit/0.24.0/accesskit/enum.Role.html)

## Platform verification matrix

Before calling the slice complete, test keyboard-only operation and at least one screen reader on each supported OS. Record OS version, screen reader, GPUI-CE version, tested flows and known gaps.

| Platform | Required manual verification |
|---|---|
| Windows | Keyboard traversal, visible focus, screen-reader names/roles/states via UI Automation |
| macOS | Keyboard traversal, VoiceOver announcements, focus restoration |
| Linux | Keyboard traversal, available screen-reader integration and semantic tree via AT-SPI |

An AccessKit tree existing is not proof that an application is usable with assistive technology.

## Security boundary

Do not add an authenticated data client until the server contract, token storage, tenant scoping, revocation and read-only permissions are independently reviewed. No production credentials, Supabase service-role access, ledger writes or payment actions belong in this prototype.

## Current certification status

- GPUI-CE dependency declarations: updated and pinned to matching published core/platform releases; compilation not yet verified.
- Navigation landmark and accessible button roles/names/descriptions: implemented in code; runtime tree not yet inspected.
- Main landmark and level-one heading: implemented in code; runtime tree not yet inspected.
- Named metric group, attention region, and priority list/list-item semantics: implemented in code; runtime tree not yet inspected.
- Pointer and Enter/Space keyboard activation: routed through the same GPUI `on_click` handler; runtime not verified.
- Accessibility action dispatch: wired through the GPUI click handler; runtime not verified.
- Keyboard-only focus traversal: Tab and Shift+Tab are bound as typed GPUI actions and dispatched through the root view's tracked focus handle. Calls use the GPUI-CE 0.2.2 `Window::focus`, `focus_next` and `focus_prev` signatures; runtime not verified.
- Screen-reader verification: not run.
- Cross-platform verification: not run.
- Desktop `Cargo.lock`: not generated; must be created by Cargo using Rust 1.95+ and committed.
- Rust compile/test: blocked by unavailable local Rust toolchain and GitHub Actions jobs previously completing with `runner_id: 0` and zero steps.

This is a release gate, not a claim of completed accessibility.
