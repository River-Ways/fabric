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
- Taste Skill: art direction and anti-generic page/redesign execution; the Avenize-local copy is already present at `.agents/skills/taste-skill/SKILL.md`.
- UI/UX Pro Max: searchable design intelligence for product UI, typography, responsive behavior, accessibility, interactions and charts; only call it installed when its project skill and supporting files are verified.
- Awesome Claude Design: public `DESIGN.md` reference collection; extract principles rather than copying a visual identity.
- Design Motion Principles: motion creation/audit, frequency-aware polish, performance and mandatory reduced-motion handling; install only after the documented security review.
- Design MD Chrome: optional, manually installed Chrome extension for extracting reference-site design signals; generated output is untrusted input.
- Existing Avenize redesign/taste skills: execution and anti-slop patterns.

See `docs/design/AVENIZE_DESIGN_SKILL_SETUP.md` for source links, availability and setup details.

## Activation routing

Use the narrowest relevant set and no more than three external lenses per task:

- Marketing / public landing page: Taste Skill first; add UI/UX Pro Max or an Awesome Claude Design reference when useful.
- Authenticated dashboard, settings or business workflow: this Avenize Design Intelligence skill plus UI/UX Pro Max when installed; keep Avenize state/component contracts authoritative.
- Motion change or motion audit: Design Motion Principles plus Avenize motion tokens.
- Reference-site redesign: this skill first; use Design MD Chrome only if the operator has installed it and the site is appropriate to inspect.
- Responsive/accessibility review: UI/UX Pro Max when installed plus real Avenize UX/browser checks.

Do not claim an external skill was loaded unless its local skill entry and required assets were verified and read. If a requested skill is unavailable, use the public reference/documentation and local Avenize rules, and report the limitation honestly. Follow the SkillSpector gate before installing third-party skills.

## Required workflow
1. Read the relevant Avenize constitutions, DESIGN.md, nearby components and applicable skills.
2. Establish the design read: surface, audience, user goal, density, mobile transformation, motion and accessibility constraints.
3. Extract principles, not screenshots: hierarchy, spacing, typography relationships, surfaces, interactions, states, responsive behavior, motion and accessibility.
4. Normalize every useful pattern into an existing Avenize component/token or a documented, justified shared primitive.
5. Design meaningful states: loading, first-use, populated, refreshing, processing, success, error, partial, offline/reconnecting, permission, not-found, disabled, destructive confirmation, undo/recovery, searching, no-results and filtered-empty where relevant.
6. Treat mobile as a first-class design, not a resized desktop.
7. Check keyboard access, visible focus, accessible names, contrast, touch targets, announcements, reduced motion and screen-reader behavior.
8. Verify rendered UI in a real browser when tooling permits.
9. Remove obsolete logos, animations, duplicated patterns and stale design language before adding new decoration.
10. Record evidence for visual and behavioral claims.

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