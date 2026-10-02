---
name: avenize-design-intelligence
description: Governing design-intelligence workflow for Avenize UI/UX implementation and review. Combines Avenize constitutional rules with external UI skill libraries, product/interface guidelines, web standards, and visual references without allowing external styles to override Avenize.
---

# Avenize Design Intelligence

This skill is mandatory for product UI, UX, redesign, marketing-interface, responsive, accessibility, motion, and visual-polish work.

## Authority order

1. `AVENIZE-DESIGN-CONSTITUTION.md`
2. `AVENIZE-BRAND-CONSTITUTION.md` and `Avenize-Brand-Guidelines.md`
3. Avenize tokens, shared primitives, and component contracts
4. `DESIGN.md`
5. This skill
6. Evidence-based platform/web guidance
7. External reference libraries
8. Agent preference

External references inform decisions. They never override Avenize identity, product behavior, accessibility, security, or business logic.

## Reference families

Use each source for the job it is good at:

- UI Skills / UI Skills Library: practical component and interface heuristics.
- UI/UX Pro Max: searchable style, typography, palette, UX, icon, motion, and product-pattern intelligence.
- Web Design Guidelines: responsive, accessibility, semantic, interaction, and implementation checks.
- Product Design Guidelines: information architecture, workflows, states, usability, and product reasoning.
- Interface Design Guidelines: hierarchy, controls, layout, feedback, and interaction conventions.
- Dribbble: visual exploration and competitive inspiration only.
- Existing Avenize skills such as `redesign-skill` and `taste-skill`: implementation and anti-slop execution patterns.

## Required workflow

### 1. Read before changing

Read the relevant Avenize constitution, `DESIGN.md`, nearby components, and existing design skills before modifying UI.

### 2. Establish the design read

State internally:

- page/product surface;
- audience;
- user goal;
- information density;
- mobile transformation;
- motion requirement;
- accessibility constraints.

Do not guess a visual style when the Avenize constitutions already establish it.

### 3. Extract principles, not screenshots

For every external reference used, extract only:

- hierarchy;
- spacing rhythm;
- typography relationship;
- surface treatment;
- interaction model;
- state behavior;
- responsive transformation;
- motion behavior;
- accessibility implication.

Never copy another product's branding, logo, proprietary visual identity, or exact composition.

### 4. Normalize into Avenize

Every useful pattern must become one of:

- existing Avenize component usage;
- existing token usage;
- a documented Avenize pattern;
- a justified new shared primitive.

Do not introduce a second token system.

### 5. Design all states

For changed interactions, account for loading, first-use, populated, refreshing, processing, success, error, partial, offline/reconnecting, permission, not-found, disabled, destructive confirmation, undo/recovery, searching, no-results, and filtered-empty states when relevant.

### 6. Mobile is a first-class design

Explicitly define how desktop interactions transform on mobile. Preserve one-handed access to critical actions where practical.

### 7. Accessibility is a release requirement

Check semantic structure, keyboard access, visible focus, accessible names, contrast, touch targets, status announcements, reduced motion, and screen-reader behavior.

### 8. Browser verification

When the change affects rendered UI, verify the actual page in a browser when tooling permits. Prefer real deployed or dev-server behavior over source-only claims.

### 9. Remove before adding

First remove obsolete logos, legacy animations, duplicated patterns, redundant cards, unnecessary decoration, and stale design language. Then add only what improves clarity or task completion.

### 10. Evidence

A design task is complete only when the implementation and relevant checks are evidenced. Do not report visual success from source inspection alone.

## Decision filter

Before shipping, answer:

1. Does this make Avenize easier to understand?
2. Does it make the next action clearer?
3. Does it preserve business context and relationships?
4. Does it remain recognizably Avenize?
5. Does it work on mobile?
6. Does it work with accessibility constraints?
7. Does it avoid unnecessary visual complexity?
8. Is the result verified in the real UI?

If a change fails these questions, fix it before calling it complete.

## Prohibited shortcuts

- Do not import a reference site's visual language wholesale.
- Do not add a UI dependency merely for a visual effect.
- Do not create local variants of shared Avenize primitives without justification.
- Do not use screenshots as implementation specifications.
- Do not accept generated-looking filler copy, fake metrics, or decorative UI without product meaning.
- Do not treat Dribbble popularity as evidence of usability.
