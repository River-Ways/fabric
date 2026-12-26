---
name: avenize-design-intelligence
description: Governing design-intelligence workflow for Avenize UI/UX implementation and review. External UI libraries and visual references inform decisions but never override Avenize constitutions.
---

# Avenize Design Intelligence

Use this skill for product UI, UX, redesign, marketing-interface, responsive, accessibility, motion, and visual-polish work.

## Authority
1. Avenize UX/UI Constitution
2. Avenize brand constitution/guidelines
3. Avenize tokens, shared primitives, and component contracts
4. DESIGN.md
5. This skill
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
- Existing Avenize redesign/taste skills: execution and anti-slop patterns.

## Required workflow
1. Read the relevant Avenize constitutions, DESIGN.md, nearby components and applicable skills.
2. Establish the design read: surface, audience, user goal, density, mobile transformation, motion and accessibility constraints.
3. Extract principles, not screenshots: hierarchy, spacing, typography relationships, surfaces, interactions, states, responsive behavior, motion and accessibility.
4. Normalize every useful pattern into an existing Avenize component/token or a documented, justified shared primitive.
5. Design meaningful states: loading, first-use, populated, refreshing, processing, success, error, partial, offline/reconnecting, permission, not-found, disabled, destructive confirmation, undo/recovery, searching, no-results and filtered-empty where relevant.
6. Treat mobile as a first-class design, not a resized desktop.
7. Use the documented 4/8/12-column, container-first dashboard composition contract where the surface is a dashboard; adapt by task and content, not by device labels alone.
8. Check keyboard access, visible focus, accessible names, contrast, touch targets, announcements, reduced motion and screen-reader behavior.
9. Verify rendered UI in a real browser when tooling permits.
10. Remove obsolete logos, animations, duplicated patterns and stale design language before adding new decoration.
11. Record evidence for visual and behavioral claims.

## Decision filter
Before shipping, confirm:
- Avenize is easier to understand.
- The next action is clearer.
- Business context and relationships remain visible.
- The result is recognizably Avenize.
- Mobile and accessibility behavior are intentional.
- Visual complexity is justified.
- The actual UI has been verified.

## Prohibited shortcuts
Do not copy another product's branding, logo, proprietary identity or exact composition. Do not create a second token system. Do not add dependencies merely for effects. Do not accept fake metrics, generated filler copy or decorative UI without product meaning.

## Responsive layout contract

For dashboard surfaces, use `docs/design/AVENIZE_LAYOUT_GRID_ARCHITECTURE.md` as the implementation contract. Prefer container queries, minmax(0, 1fr), explicit min-width: 0 boundaries, task-based reflow, and content resilience at 320px, 768px, 1280px and 200% zoom. Keep Avenize brand tokens authoritative. Do not call a source-level check a browser verification; record the actual route, viewport, browser and result.
