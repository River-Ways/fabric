# Avenize System Primitive Closure — 2026-10-08

This register is the implementation contract for the depth-closure program.

## Canonical principle
If a concept appears across multiple business surfaces, it must be represented by one reusable system primitive rather than a module-specific implementation.

## Closure checklist
- Person / universal staff identity / avatar
- Organization hierarchy
- Relationships
- Universal business objects
- Activity + timeline
- Business events
- Tasks + assignment
- Status / lifecycle / priority
- Approvals
- Workflows / automation
- Notifications / attention
- Documents / conversations
- Custom fields / tags / saved views
- Global search / command
- Goals / metrics
- Money / assets / calendar / location
- Permissions / audit
- Integrations / connections
- AI agent / memory / business context
- Presence
- Cross-module continuity
- Marketing-to-revenue continuity
- Executive intelligence
- Design-system consistency
- Accessibility / i18n resilience

## Evidence recorded in this wave
- Added canonical primitive contract registry at `src/lib/businessPrimitiveRegistry.ts`.
- People directory now uses the canonical Avatar component and `staff.avatar_url`.
- Meetings load and display staff avatars.
- Expense claims display staff avatars.
- Leave approvals display requester avatars.
- Asset assignments display staff avatars.
- Work remains intentionally additive: the registry documents and composes existing domain sources instead of introducing duplicate tables.

## Verification rule
A primitive is not considered complete merely because the registry lists it. Each primitive must be verified against its domain source, UI surfaces, cross-module relationships, permissions, automation, search and AI context before final production closure.

## Remaining infrastructure constraint
GitHub-hosted Actions remains blocked by the repository/account Actions spending-limit incident already documented in the repository. This is independent of application implementation and is not treated as a product-depth blocker.
