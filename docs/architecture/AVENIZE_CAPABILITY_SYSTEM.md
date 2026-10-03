# Avenize Capability System

**Status:** Implemented foundation  
**Date:** 2026-10-03

## Model
Avenize separates five concepts:
- **Skill** — reusable business behavior.
- **Agent** — accountable role that selects skills.
- **Tool / MCP** — bounded execution access.
- **Workflow** — ordered, durable execution.
- **Human approval** — required control for consequential actions.

The capability registry is the bridge between these layers.

## Runtime surface
The `/app/capabilities` surface exposes the current governed inventory to authenticated users with the existing intelligence module gate.

The surface reports:
- capability identifier
- owner
- status
- implementation/reference patterns
- risk control

It does not grant permissions. Existing Avenize auth, RLS, module access and approval controls remain authoritative.

## Current implemented capabilities
- Business Maps
- Agent Organization
- Capability Registry

## Design rule
External projects are patterns and references, not automatic dependencies. Avenize only adopts a dependency when there is a concrete runtime need, an acceptable maintenance/security posture, an owner, and a verification path.

## Verification gate
A capability is not marketing-ready merely because its code exists. Production readiness requires source validation plus rendered/browser verification and tenant/security checks.
