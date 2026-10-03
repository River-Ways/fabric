# Avenize Design Skill Stack

**Status:** Governing review map  
**Effective:** 2026-10-03

This document maps external design skill families into the existing Avenize design system. It does **not** create a competing design system.

## Authority order

Avenize constitutions and tokens remain authoritative. External skills are review lenses only.

**Constitution → Design system → Reference lens → Avenize implementation → Browser verification → Legacy sweep**

## Seven reference lenses

| Lens | Primary use | Avenize output |
|---|---|---|
| Impeccable | Visual critique, polish, hierarchy, consistency | Concrete cleanup/refinement findings |
| UI/UX Pro Max | Pattern, typography, UX and product-pattern exploration | Candidate principles normalized into Avenize tokens/components |
| Emil Kowalski | Motion, timing, easing, interaction quality | Purposeful motion states with reduced-motion behavior |
| shadcn/ui | Component composition and implementation patterns | Avenize-native components, never an imported second visual identity |
| interaction-design | Affordances, feedback, transitions, state behavior | Explicit interaction/state contracts |
| interface-design | Hierarchy, controls, density, visual organization | Clear information architecture and component composition |
| web-design-guidelines | Accessibility, responsive behavior, semantic quality | Browser-verifiable accessibility/responsive checks |

## Mandatory normalization

No reference is implemented directly.

1. Identify the principle.
2. Check whether Avenize already has a token, primitive or component.
3. Extend the existing contract when possible.
4. Create a shared primitive only when the behavior is genuinely reusable.
5. Verify desktop and mobile behavior.
6. Verify accessibility and reduced motion.
7. Sweep obsolete visual language from the affected surface.

## Legacy-zero rule

A redesign is not closed while an affected surface still contains:

- retired logos or marks;
- obsolete animation systems;
- duplicate component patterns;
- stale typography/color treatment;
- legacy copy that contradicts current product positioning;
- one-off visual hacks that bypass Avenize tokens;
- decorative UI without product meaning.

## Evidence standard

Every design closeout should identify:

- files/components changed;
- design principles applied;
- legacy patterns removed;
- browser routes/surfaces verified;
- mobile behavior verified;
- accessibility checks performed;
- remaining findings, if any.

## Relationship to existing governance

This stack is subordinate to:

- `AVENIZE-DESIGN-CONSTITUTION.md`
- `AVENIZE-BRAND-CONSTITUTION.md`
- `DESIGN.md`
- `docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md`
- `.agents/skills/avenize-design-intelligence/SKILL.md`
