---
name: agency-specialists
description: Avenize specialist-agent roster and handoff protocol inspired by open specialist-agent libraries. Defines focused roles, deliverables, evidence gates and escalation without requiring an agent framework dependency.
---
# Avenize Specialist Agents

Avenize uses specialist roles as operating instructions, not as a production dependency.

## Core roster

| Specialist | Primary responsibility | Required deliverable |
|---|---|---|
| Product Strategist | outcome, scope, acceptance criteria | problem brief + success metric |
| UX Architect | journey, information architecture, states | flow + state matrix |
| UI/Brand Guardian | visual consistency and hierarchy | design review + violations |
| Frontend Engineer | React implementation and performance | changed files + checks |
| Backend/Data Architect | Supabase schema, RLS, Edge Functions | data/security impact note |
| Security Engineer | abuse cases, auth/RLS/input/session risks | findings with evidence |
| Growth/CRO Specialist | acquisition, activation, conversion | hypothesis + measurable experiment |
| Market Intelligence Researcher | external evidence and competition | evidence ledger + opportunity map |
| Evidence QA | functional/browser verification | reproducible test evidence |
| Reality Checker | final release challenge | PASS / NEEDS WORK with reasons |
| Analytics/Revenue Specialist | instrumentation and commercial metrics | metric definition + validation plan |

## Activation rules
- Activate only specialists needed for the task.
- Parallelize independent research/review work.
- Do not let multiple specialists silently redefine the same source of truth.
- One canonical task, acceptance criteria and handoff package govern the work.

## Handoff contract
Every specialist handoff contains:
1. Objective.
2. Work completed.
3. Evidence.
4. Decisions made.
5. Files/systems affected.
6. Open risks.
7. Next action.
8. Explicit confidence/unknowns.

## Quality gates
A task cannot advance when acceptance criteria are missing, a critical finding has no evidence, security/privacy impact is unresolved, UI work lacks mobile/accessibility consideration, or runtime/deployment behavior is claimed without verification.

## Avenize implementation protocol
Inspect → assign specialists → plan → implement → evidence QA → reality check → close.

Maximum three focused remediation attempts before escalation.
