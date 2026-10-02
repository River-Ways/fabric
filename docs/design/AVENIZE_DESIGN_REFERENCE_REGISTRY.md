# Avenize Design Reference Registry

Status: active implementation reference  
Authority: subordinate to the Avenize constitutions and `DESIGN.md`

## Purpose

This registry tells Avenize agents where to obtain design intelligence and how to use it without importing external product identities.

| Reference | Primary use | Not authoritative for |
|---|---|---|
| UI Skills / UI Skills Library | Practical UI heuristics and component checks | Avenize brand or product behavior |
| UI/UX Pro Max | Design-pattern, style, typography, UX and visual exploration | Avenize tokens or identity |
| Web Design Guidelines | Accessibility, responsive and interaction quality | Product-specific business rules |
| Product Design Guidelines | Flows, IA, usability and product reasoning | Avenize visual identity |
| Interface Design Guidelines | Controls, hierarchy and interaction conventions | Avenize brand |
| Dribbble | Visual inspiration and competitive exploration | Usability, accessibility or implementation authority |

## Avenize normalization rule

**Reference → principle → Avenize pattern → shared component/token → browser verification**

Never:

**Reference → copy**

## Review dimensions

Every meaningful UI review should inspect:

- hierarchy and clarity
- task completion and next action
- information density
- business-object relationships
- responsive/mobile transformation
- keyboard and screen-reader behavior
- contrast and touch targets
- loading/error/empty/recovery states
- motion purpose and reduced-motion behavior
- performance
- legacy UI leakage
- Avenize brand continuity

## Current Avenize design anchors

- `AVENIZE-DESIGN-CONSTITUTION.md`
- `AVENIZE-BRAND-CONSTITUTION.md`
- `Avenize-Brand-Guidelines.md`
- `DESIGN.md`
- `src/styles/avenize-design-constitution.css`
- `.agents/skills/redesign-skill/SKILL.md`
- `.agents/skills/taste-skill/SKILL.md`

## Anti-regression principle

A new design direction is not complete until obsolete Avenize visual language is removed from the affected surface. New and legacy treatments must not coexist accidentally.
