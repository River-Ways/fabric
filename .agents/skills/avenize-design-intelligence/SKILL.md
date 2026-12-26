---
name: avenize-design-intelligence
description: Governing design-intelligence workflow for Avenize UI/UX implementation and review. External UI libraries and visual references inform decisions but never override Avenize constitutions.
---

# Avenize Design Intelligence

Use this skill for product UI, UX, redesign, marketing-interface, responsive, accessibility, motion, layout/grid architecture and visual-polish work.

## Authority
1. Avenize UX/UI Constitution
2. Avenize brand constitution/guidelines
3. Avenize tokens, shared primitives, and component contracts
4. DESIGN.md
5. This skill and `docs/design/AVENIZE_LAYOUT_GRID_ARCHITECTURE.md`
6. Evidence-based web/platform guidance
7. External reference libraries
8. Agent preference

External references are inputs, never authorities.

## Reference families
- Impeccable: visual critique, polish, hierarchy and consistency review.
- UI Skills / UI Skills Library: practical component and interface heuristics.
- UI/UX Pro Max: searchable style, typography, palette, UX, icon, motion and product-pattern intelligence.
- web-design-guidelines: responsive, accessibility, semantic and interaction checks.
- Product Design Guidelines: information architecture, workflows, states and usability.
- interface-design: hierarchy, controls, density and visual organization conventions.
- interaction-design: affordances, feedback, transitions and state behavior.
- Emil Kowalski: motion, timing, easing and interaction-quality principles.
- shadcn/ui: project-aware component composition and implementation patterns.
- Dribbble: visual exploration only, never proof of usability.
- Existing Avenize redesign/taste skills: execution and anti-slop patterns.\n- Avenize Layout & Grid Architecture: task-adaptive 12/8/4 composition, container-first responsiveness and reflow acceptance.

## Required workflow
1. Read the relevant Avenize constitutions, DESIGN.md, nearby components and applicable skills.
2. Establish the design read: surface, audience, user goal, density, mobile transformation, motion and accessibility constraints.
3. Extract principles, not screenshots: hierarchy, spacing, typography relationships, surfaces, interactions, states, responsive behavior, motion and accessibility.
4. Normalize every useful pattern into an existing Avenize component/token or a documented, justified shared primitive.
5. For layout work, apply the 12/8/4 column model and container-first rules in `docs/design/AVENIZE_LAYOUT_GRID_ARCHITECTURE.md`; do not create a competing grid or token system.\n6. Design meaningful states: loading, first-use, populated, refreshing, processing, success, error, partial, offline/reconnecting, permission, not-found, disabled, destructive confirmation, undo/recovery, searching, no-results and filtered-empty where relevant.
7. Treat mobile as a first-class design, not a resized desktop.
8. Check keyboard access, visible focus, accessible names, contrast, touch targets, announcements, reduced motion and screen-reader behavior.
9. Verify rendered UI in a real browser when tooling permits.
10. Remove obsolete logos, animations, duplicated patterns and stale design language before adding new decoration.
11. Record evidence for visual and behavioral claims.

## Visual Design Critic\n\nFor substantial layout reviews, assess alignment, container logic, rhythm, 12/8/4 transformations, nested grids, density, task fit, zoom/reflow, overflow, state resilience and unnecessary complexity. Findings must identify the surface, evidence, user impact, correction and verification method. Do not report aesthetic preference alone as a defect.\n\n## Decision filter
Before shipping, confirm:
- Avenize is easier to understand.
- The next action is clearer.
- Business context and relationships remain visible.
- The result is recognizably Avenize.
- Mobile and accessibility behavior are intentional.
- Visual complexity is justified.
- The actual UI has been verified.\n- Responsive changes pass 320px reflow and 200% zoom.

## Prohibited shortcuts
Do not copy another product's branding, logo, proprietary identity or exact composition. Do not create a second token system. Do not add dependencies merely for effects. Do not accept fake metrics, generated filler copy or decorative UI without product meaning.