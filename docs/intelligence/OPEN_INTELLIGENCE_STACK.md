# Avenize Open Intelligence Stack
Status: implemented foundation
Cost policy: no paid dependency added.

## Objective
Combine specialist coding agents, persistent codebase context, evidence-first research, OpenMAIC-inspired learning flows, optional content/video workflows, and future specialist-model R&D without turning these projects into Avenize runtime dependencies.

## Production boundary
These projects are an agent/research capability layer around the product. They are not required in the production bundle. This avoids extra hosting, attack surface, dependency and recurring cost before ads.

## Capability map
| Capability | Action | Status |
|---|---|---|
| OpenClaude | Agent operating skill | Active for development |
| Codebase Memory MCP | Persistent local code intelligence pattern | Active operating skill; optional local tool |
| Agency Specialists | Focused roles, handoffs and evidence gates | Active operating skill |
| Graft/context-governance | Small, structured code reads and context discipline | Reference pattern; no runtime dependency |
| Academic Research | Evidence contract/workflow | Active |
| OpenMAIC | Learn → understand → decide → implement → measure | Design foundation |
| OpenMontage | Research → script → storyboard → asset → edit → measure | Content pipeline foundation |
| Invidious | Optional research source | Not a production dependency |
| MiniMind | Specialist-model R&D | Research only |

## Intelligence model
Business data + external evidence → normalize → classify fact/observation/inference → detect gaps → identify opportunity → generate action → measure outcome.

## Guardrails
- No automatic external publication of client-derived intelligence.
- No cross-tenant data exposure.
- Tenant data remains subject to existing Supabase RLS and authorization.
- External research retains source and date.
- Aggregation uses minimum necessary data.
- Sensitive client data is not sent to external research services without an approved data boundary.
- Incomplete evidence must be labelled as such.
- Derived codebase indexes are caches, never the source of truth.

## Roadmap
Wave 1: skills, evidence contract, specialist roster, orchestration contract, content pipeline foundation.
Wave 2: Research workspace, evidence records, country/industry comparison, evidence-linked opportunity cards.
Wave 3: Academy learning journeys and outcome tracking.
Wave 4: optional video ingestion and MiniMind cost/performance experiments.

## Success criterion
Avenize can move from data → evidence → insight → opportunity → action → measured result without requiring a new paid infrastructure dependency for each step.
