---
name: avenize-business-map
description: Build and explain Avenize Business Maps from verified operational and intelligence evidence.
---

# Avenize Business Map Skill

## Purpose
Turn verified Avenize relationships into a business-readable map. The map is an explanation layer, never a source of truth.

## Canonical lenses
- People
- Customers
- Work
- Money
- Decisions
- Outcomes
- Systems

## Evidence contract
Every meaningful node or edge must come from an authoritative Avenize source: database/RLS, domain specification, business event, executable test, or production verification. Missing evidence is UNKNOWN.

## Operating rules
1. Start with the business question, not the diagram.
2. Reuse the existing context graph and intelligence RPCs.
3. Keep tenant authorization in the existing backend/RLS path.
4. Prefer the smallest map that answers the question.
5. Use plain business language first; expose technical detail progressively.
6. Never invent metrics, relationships, causality, or outcomes.
7. Reduced motion and keyboard/mobile interaction are required.
8. If graph data is unavailable, keep the surrounding product usable and state that relationship intelligence is unavailable.

## Avenize presentation grammar
Person → Customer → Work → Money → Decision → Outcome.

Technical entity types and relationship names may be shown on inspection but do not replace the CEO vocabulary.

## Verification
UI changes require typecheck, unit/e2e coverage where applicable, and browser verification before being called complete.
