# GPUI desktop accessibility and interaction gate

**Applies to:** `experiment/rust-gpui-desktop-foundation`  
**Status:** Acceptance criteria; not yet implemented or certified  
**Scope:** First interactive desktop vertical slice only

GPUI exposes its accessibility tree through AccessKit. That integration does not automatically make custom controls accessible: the application must supply meaningful semantics and respond to keyboard and assistive-technology actions.

## Required behavior

- Every pointer-operable navigation item and action has an equivalent keyboard path.
- Tab and Shift+Tab follow a predictable order; focus is visible and never disappears behind a panel.
- Enter and Space activate focused controls.
- Escape closes transient surfaces and restores focus to the trigger where appropriate.
- Navigation exposes its role, accessible name and selected/current state.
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

## Platform verification matrix

Before calling the slice complete, test keyboard-only operation and at least one screen reader on each supported OS. Record OS version, screen reader, GPUI version, tested flows and known gaps.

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
- Interactive navigation: not implemented.
- Keyboard actions: not implemented.
- AccessKit semantics: not implemented/verified.
- Screen-reader verification: not run.
- Cross-platform verification: not run.
- Rust compile/test: blocked by unavailable Rust toolchain / CI runner allocation.

This is a release gate, not a claim of completed accessibility.
