# Avenize Agent Organization Model

## Objective
Create a governed multi-agent operating layer without creating a second business system.

The design extracts the useful organizational idea from Paperclip: agents should have explicit responsibilities, capabilities, ownership and workflows. Avenize remains the authority for business data, permissions and outcomes.

## Agent registry contract
Each agent definition must identify: agent key, display name, role, owner, skills, allowed tools, business scopes, approval policy, evidence policy, outcome policy and status.

## Initial registry
| Agent | Role | Primary responsibility |
|---|---|---|
| Sarah | Business orchestrator | Understand intent, retrieve evidence, coordinate actions |
| Growth | Growth intelligence | SEO, acquisition, campaign and growth workflows |
| Finance | Finance operator | Cash, receivables, payables and financial workflows |
| Operations | Operations operator | Projects, process, meetings and delivery |
| People | People operator | HR and organization workflows |
| Engineering | Engineering operator | Internal quality, security, deployment and governance |

These are logical roles; they do not imply that all agents are currently deployed.

## Permission model
Agent permissions are additive only through existing Avenize authorization. The agent layer cannot grant itself access. Sensitive operations must pass existing server-side authorization and approval gates.

## Event and learning loop
Intent → evidence → decision/proposal → approved action → business event → outcome → historical learning.

The business event bus and existing claims/outcome loop are reused. No parallel event store is introduced.

## Implementation status
- Governance skill: implemented.
- Agent model: documented.
- Runtime registry/UI execution: pending.
- Production verification: pending.
