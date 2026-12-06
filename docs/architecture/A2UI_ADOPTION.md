# A2UI adoption contract

## Protocol baseline

Avenize targets the stable A2UI 1.0 protocol, not a home-grown approximation and not the earlier internal AgentSurface schema as a wire format. A2UI separates protocol messages, data model and component catalogue; Avenize remains the renderer host and owns all visual components, authorization and business actions.

## Integration approach

1. Use the maintained React renderer and shared web core packages: `@a2ui/react` and `@a2ui/web_core`.
2. Pin compatible package versions and update the package lockfile through the repository's normal package-manager workflow. Do not hand-edit lockfile integrity values.
3. Advertise only an Avenize-owned component catalogue. Start with read-only text, layout, metric, list and chart surfaces; introduce forms and approval controls only after server-side action authorization is integrated.
4. Process protocol messages through the official message processor. Keep transport framing (SSE/WebSocket/agent response) separate from protocol processing and React rendering.
5. Treat all incoming messages and data-model values as untrusted. Enforce payload size, component count, ID uniqueness, valid references, supported catalogue names and bounded string/array lengths.
6. Never allow the agent to supply executable code, arbitrary HTML, arbitrary URLs, SQL, permission claims, tenant IDs or direct database mutations.
7. User actions are intents only. Resolve action names against a server-owned allowlist, then re-check identity, tenant membership, role, module entitlement, resource ownership and current record state at execution time. Require explicit confirmation for consequential actions and audit the result.
8. Support progressive updates only within a surface/session owned by the authenticated user. Clear surface state on logout, tenant/workspace switch or authorization loss.

## Avenize-specific catalogue policy

- Reuse Avenize design tokens and native components; generated UI must not introduce an independent visual system.
- Keep data display separate from action declarations.
- Provide accessible labels, keyboard operation, visible focus, responsive layouts and reduced-motion behavior.
- Use a human-readable fallback when a component is unsupported or a message is rejected.
- Do not expose sensitive business data merely because it can be represented in a UI.

## Current status

The current TrustedAgentSurface is an internal, restricted prototype and is not A2UI protocol compliant. The current event-to-mood mapper accepts only a small typed set of trusted domain event names; it is not a business-event subscription and does not fetch data or execute actions.

## Exit criteria

- Official A2UI 1.0 React/core packages integrated with a pinned, lockfile-backed dependency set.
- Avenize catalogue and renderer registered and covered by schema/catalogue compatibility tests.
- Message lifecycle, references, updates, data binding and teardown covered by tests.
- Server-side action authorization and audit tests prove tenant and role boundaries.
- Accessibility, reduced-motion, mobile, performance and malformed-payload tests pass.
- Independent review confirms no production data or privileged action can be reached through renderer input alone.
