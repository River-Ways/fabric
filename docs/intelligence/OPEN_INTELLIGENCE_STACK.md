# Avenize Open Intelligence Stack
Status: implemented foundation
Cost policy: no paid dependency added.
## Objective
Combine OpenClaude-compatible implementation agents, evidence-first research, OpenMAIC-inspired learning flows, optional video research ingestion, and MiniMind as future specialist-model R&D.
## Production boundary
These projects are not runtime dependencies of Avenize by default. This is an agent/research capability layer around the product to avoid extra bundle, hosting, attack-surface and dependency cost before ads.
## Capability map
| Capability | Action | Status |
|---|---|---|
| OpenClaude | Agent operating skill | Active for development |
| Academic Research | Evidence contract/workflow | Active |
| OpenMAIC | Learn → understand → decide → implement → measure | Design foundation |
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
## Roadmap
Wave 1: skills, evidence contract, documentation.
Wave 2: Research workspace, evidence records, country/industry comparison, evidence-linked opportunity cards.
Wave 3: Academy learning journeys and outcome tracking.
Wave 4: optional video ingestion and MiniMind cost/performance experiments.
## Success criterion
Avenize can move from data → evidence → insight → opportunity → action → measured result without requiring a new paid infrastructure dependency for each step.
