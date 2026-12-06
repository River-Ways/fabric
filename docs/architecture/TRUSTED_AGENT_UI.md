# Trusted agent-generated UI foundation

## Scope

This is Avenize's internal, versioned view-model boundary for agent-generated surfaces. It is **not** a claim of full wire-protocol conformance with the A2UI specification. A future A2UI adapter must translate validated protocol messages into this model; protocol parsing must remain separate from rendering.

## Security contract

- Agent output is untrusted data. Parse it with `parseAgentSurface` before rendering.
- Only the three registered node types are supported: text, metric and action.
- Unknown fields are ignored; unknown node types, duplicate IDs, invalid values and oversized surfaces are rejected.
- Action IDs are inert strings. The renderer only displays actions explicitly present in the host-provided allowlist.
- The host owns action execution, authorization, tenant scoping, confirmation and audit logging. A rendered button is not authorization.
- No agent-provided HTML, CSS, JavaScript, URLs, SQL or component names are executed.
- Never send secrets or cross-tenant records into an agent context.

## Current implementation boundary

`TrustedAgentSurface` renders the validated model with native Avenize styles. The AVEN companion is a lightweight, dismissible UI affordance with accessible controls and no autonomous data access. It is intentionally not yet wired to business events or an AI action endpoint.

## Required next steps

1. Add an independently tested adapter for the chosen A2UI protocol version.
2. Define a versioned catalogue for forms, tables, charts, approvals and workflow controls.
3. Resolve action IDs through server-side authorization and existing domain services.
4. Add tenant-isolation, permission, schema-fuzzing, accessibility and reduced-motion tests.
5. Connect AVEN moods to verified domain events and user-controlled frequency/preferences.
