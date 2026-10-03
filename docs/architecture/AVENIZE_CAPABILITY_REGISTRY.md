# Avenize Capability Registry

The registry is the bridge between Skills, Agents and Tools.

| Capability | Layer | Source of truth | Status |
|---|---|---|---|
| Business Maps | Intelligence / UX | Context graph + evidence contract | Implemented foundation |
| Agent Organization | Agent governance | Agent Organization Model | Governance implemented |
| Skills | Capability | .agents/skills/ + skill contracts | Existing + expanding |
| Business Memory | Knowledge | Existing organizational memory/knowledge surfaces | Existing foundation; consolidation required |
| Growth Intelligence | Growth | Existing growth/SEO surfaces | Existing foundation; external data connectors may be added later |
| Knowledge Workflows | Workflow | Existing workflow/automation system | Existing foundation |
| Engineering Skills | Internal engineering | Repository governance/scripts | Existing foundation |

## Registry rules
1. Do not import a capability merely because an upstream project has it.
2. Reuse Avenize's existing data, RLS, events and workflow primitives.
3. A new dependency must have a concrete runtime need and an acceptable maintenance/security profile.
4. Planned capabilities must be marked pending, never presented as shipped.
5. Every capability must have an owner, evidence contract and verification path.
