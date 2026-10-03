---
name: archify-business-maps
description: Governing workflow for using Archify-style source-backed visualization in Avenize. Converts verified Avenize repository, schema, workflow, and intelligence evidence into interactive architecture, workflow, sequence, dataflow, and lifecycle artifacts without creating a second source of truth.
---

# Avenize Archify Business Maps

## Purpose
Use the Archify capability as a visualization and evidence layer for Avenize. The canonical truth remains the Avenize repository, Supabase migration chain, production contract, RLS, state machines, tests, and live verification.

Archify output is an interpretation of that evidence, never a replacement for it.

## Avenize authority order
1. Avenize Product / Excellence / Design constitutions.
2. Canonical database migrations and RLS policies.
3. Production contract and generated manifests.
4. Authoritative domain specifications and state machines.
5. Executable tests and production verification.
6. Existing Avenize intelligence RPCs and client adapters.
7. Archify visualization.
8. Agent interpretation.

Never promote a diagram claim above its source evidence.

## Supported map types
- architecture — platform, modules, services, boundaries and dependencies.
- workflow — business processes, approvals, automations and operational journeys.
- sequence — request/event/API lifecycles.
- dataflow — entity/data movement, lineage and intelligence pipelines.
- lifecycle — state machines, transitions, retries and terminal outcomes.

## Avenize canonical business map
The primary user-facing abstraction is **Business Map**, not Architecture.

Preferred CEO language:
- People
- Customers
- Work
- Money
- Decisions
- Systems

Developer evidence can remain available through progressive disclosure.

## Required evidence
Every important node/relationship must be traceable to one or more of:
- source file + symbol/function
- migration + table/RPC/policy
- executable test
- production verification result
- authoritative business event/state transition

If evidence is missing, label the relationship as unknown/unverified. Never infer a dependency because two modules appear related.

## Existing Avenize graph authority
Reuse the existing context graph and intelligence layer:
- entity_relationships / recursive_neighbors
- business_relationships
- graph_overview
- propagate_impact
- business event bus
- governed metrics
- business health
- recommendations / outcome loop

Do not create a parallel graph database or duplicate relationship model.

## Design requirements
- Avenize visual language overrides Archify defaults.
- Business context before technical terminology.
- One primary narrative/path at a time.
- Progressive disclosure instead of permanent inspector chrome.
- Semantic color only; no decorative graph colors.
- Static meaning must survive without animation.
- Mobile must remain usable; desktop density is not allowed to become the mobile layout.
- Evidence and confidence are visible but quiet.
- Never expose secrets, privileged credentials, service-role data, or cross-tenant information.

## Generation procedure
1. Establish the exact business question.
2. Identify the canonical Avenize sources.
3. Trace the relevant relationships and state transitions.
4. Build the smallest connected map that answers the question.
5. Attach provenance/evidence to nodes and relationships.
6. Validate tenant scope and authorization boundaries.
7. Validate the artifact against source evidence.
8. Run the relevant Avenize tests / browser verification when UI is changed.
9. Keep the generated artifact separate from canonical source code unless the artifact is intentionally versioned documentation.
10. Report verified, inferred, and unavailable evidence separately.

## Prohibited shortcuts
- No invented nodes or relationships.
- No fake business metrics.
- No cross-company aggregation in tenant views.
- No second authorization system.
- No direct privileged database access from the browser.
- No copying Archify branding into Avenize.
- No dependency added solely to make a diagram prettier.
