# Avenize Business Map Model

## North star
**See how the business is connected.**

The map is a visual interpretation of the same operational data that powers Avenize. It does not create a separate model.

## Relationship grammar
Person → Customer → Work → Money → Decision → Outcome

This is a presentation grammar, not a database schema. Each link must resolve to canonical Avenize evidence.

## Core domains
### People
Staff, roles, departments, organisational units, owners and participants.

### Customers
Leads, customers, deals, quotes, invoices and customer-facing activity.

### Work
Projects, tasks, approvals, meetings, operations and delivery dependencies.

### Money
Quotes, invoices, payments, transactions, cash flow and financial obligations.

### Decisions
Recommendations, risks, goals, approvals, simulations and owner actions.

### Outcomes
Recorded business results, recommendation effectiveness, completion and historical learning.

### Systems
Avenize modules, event bus, intelligence engines, integrations and production infrastructure.

## Map behaviour
### Focus
Selecting an entity should reveal its immediate connected context first. Secondary relationships are progressively disclosed.

### Trace
A user can trace a path from an origin to an outcome and inspect the evidence behind each meaningful edge.

### Impact
Scenario questions use the existing propagate_impact authority. Numeric effects must retain the FACT / INFERENCE / UNKNOWN classification.

### Empty state
When no relationship data exists, say so plainly. Do not manufacture a connected graph.

### Failure state
If the graph RPC is unavailable, the surrounding business surface remains functional and the map reports that relationship intelligence is temporarily unavailable.

## CEO mode
Technical labels are translated into business language.

Example:
deal → generates → invoice → settles_by → payment

becomes:
**Deal → Invoice → Payment**

with the detailed technical relationship available on inspection.

## Technical mode
The same path may expose:
- entity type,
- entity ID,
- relationship,
- source,
- migration/function,
- evidence state,
- last verification.

Technical mode must never change the underlying data.

## Mobile
On narrow screens:
- one focused entity/path at a time,
- horizontal overflow is avoided,
- details appear as a sheet/drawer,
- evidence is progressively disclosed,
- no permanently visible side inspector.

## Accessibility
- keyboard-focusable nodes and controls,
- visible focus,
- semantic labels,
- non-color evidence/state cues,
- reduced-motion support,
- readable text sizes,
- touch targets of at least the existing Avenize minimum.

## Integrity rule
**The map can explain Avenize, but the map can never become the authority for Avenize.**
