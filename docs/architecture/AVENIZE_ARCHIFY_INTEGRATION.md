# Avenize × Archify Business Intelligence Integration

**Status:** Implemented foundation  
**Date:** 2026-10-03

## Objective
Give Avenize a source-backed visual intelligence layer that makes business structure, relationships, workflows, data movement and downstream impact understandable without turning the product into a developer diagramming tool.

Archify is used as a visualization capability. Avenize remains the authority.

## Existing foundation
Avenize already contains the required graph/intelligence primitives:
- Context graph and entity relationships.
- graph_overview(business_id) for connected-system summaries.
- propagate_impact(...) for bounded downstream scenario propagation.
- business_relationships(...) / recursive neighbor traversal.
- Business event bus and relationship derivation.
- Governed metrics, business health, recommendations and outcome learning.
- Executive Cockpit integration that already reads the graph overview and impact simulator.

The implementation therefore composes the existing system instead of introducing a second graph.

## Canonical Business Map
The Avenize Business Map has six top-level business lenses:

| Lens | Meaning |
|---|---|
| People | staff, roles, teams, organisation structure |
| Customers | leads, customers, deals, invoices and relationships |
| Work | projects, tasks, approvals, operations and meetings |
| Money | quotes, invoices, payments, cash and financial outcomes |
| Decisions | recommendations, risks, goals, approvals and outcomes |
| Systems | modules, integrations, automations, AI and infrastructure |

Technical details are progressive disclosure from the same evidence graph.

## Evidence contract
Every relationship shown by a source-backed map must resolve to:
1. canonical Avenize object / migration,
2. source implementation,
3. executable verification where available,
4. production verification where available.

Evidence states:
- VERIFIED — directly supported by implementation and/or production evidence.
- INFERRED — relationship exists but the displayed interpretation is derived.
- UNKNOWN — relationship cannot be established from available evidence.

The map must never silently turn UNKNOWN into VERIFIED.

## Tenant/security boundary
Business maps are tenant-scoped. The browser may consume only the existing authenticated/RLS-bounded RPC results.

Archify artifacts must not contain:
- service-role credentials,
- secrets,
- private cross-tenant aggregates,
- hidden administrative data,
- raw authentication tokens.

## Canonical map catalogue
1. Business OS architecture.
2. Customer journey.
3. Revenue/payment flow.
4. Project/workflow lifecycle.
5. People/organisation structure.
6. AI/Sarah tool and decision flow.
7. Meeting lifecycle.
8. Permissions/RLS boundary.
9. Integration topology.
10. Deployment/production topology.
11. Business event → intelligence → decision → outcome flow.
12. Scenario/impact propagation.

## Product surface
The customer-facing concept is **Business Map**.

Do not expose Archify terminology as the primary product language.

The Executive Cockpit remains the first integration point because it already contains:
- graph overview,
- connected-system summary,
- impact simulation.

A dedicated Business Map surface can later provide focused lenses without changing the underlying authority.

## Agent workflow
The repository skill at .agents/skills/archify-business-maps/SKILL.md governs agent use.

Agents should generate maps from evidence after reading:
- product/excellence constitutions,
- master architecture,
- domain specifications,
- canonical data model,
- relevant migrations,
- relevant frontend adapters,
- executable verification.

## Acceptance criteria
The integration is considered structurally complete when:
- Archify capability is available as an Avenize agent skill.
- Existing graph RPCs are reused.
- No duplicate graph authority is introduced.
- Business Map vocabulary is defined.
- Evidence states are explicit.
- Tenant/security constraints are explicit.
- Existing Executive Cockpit graph/impact functionality remains the first UI integration point.

Visual quality and dedicated map UI remain separate implementation work; they must be verified in a browser before being called complete.
