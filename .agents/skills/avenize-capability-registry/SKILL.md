# Avenize Capability Registry

## Purpose
Maintain a governed inventory of what Avenize can execute, what is only a foundation, and what remains operator-controlled.

## Authority
1. Avenize constitutions and tenant/RLS policy.
2. Existing production data, RPCs, events and workflows.
3. Capability registry status.
4. External patterns only as implementation references.

## Rules
- A capability is not considered implemented because a repository or library exists.
- Every capability must have an owner, status, risk classification and verification path.
- Reuse native Avenize primitives before adding a dependency.
- Skills describe reusable behavior; agents define responsibility; tools/MCP define execution access; workflows define sequencing; humans retain approval for consequential actions.
- Never bypass tenant RLS, auth, audit events or approval gates.
- Never expose credentials, secrets or another tenant's data.
- Mark uncertain capabilities as foundation/operator-ready rather than silently upgrading them.

## Status meanings
- native: Avenize already provides the capability through existing production infrastructure.
- implemented: the capability has a concrete Avenize runtime surface and governance contract.
- native-foundation: relevant primitives exist but the capability is not a complete product surface.
- operator-ready: safe for controlled operator execution, not autonomous product behavior.
- closed: intentionally not being introduced as a runtime capability.

## Verification
For UI capability changes, verify typecheck/build, route registration, authenticated rendering, tenant isolation and browser behavior before production merge.
