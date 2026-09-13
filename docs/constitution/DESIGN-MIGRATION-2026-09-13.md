# Avenize Design Constitution v2 — Source Migration Record

Date: 2026-09-13

The design/brand enforcement branch is executing a deterministic source migration across rendered pages and components. Legacy semantic color utilities and literal UI styling values are being moved to the approved Avenize token layer; native browser dialogs are being replaced with the canonical in-app dialog system; remaining decorative motion is being removed where it does not communicate state.

The migration runner is intentionally branch-scoped and one-time. It will be removed after the verified source migration so normal development does not mutate source automatically.

The release gate remains closed until the verified source, production, payment and real-journey checks pass.

Verification is intentionally run after the source migration, not before it, so the gate measures the actual post-fix tree.
