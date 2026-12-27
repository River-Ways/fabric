---
name: avenize-interface
description: Design and review Avenize product interfaces for clarity, premium visual quality, accessible motion, responsive behavior and consistency with the product constitution.
---

# Avenize interface

Use for marketing pages, dashboards, forms, workflows, navigation, responsive layouts, interaction design and motion.

## Product design constraints

- Avenize is a Business Operating System: interfaces should reveal business state, explain why it matters and make the next action clear.
- Preserve the established Avenize brand system, design tokens, typography, components and page conventions. Inspect the live code before introducing new patterns.
- Favor calm hierarchy, human language, strong information design and restrained visual effects. Avoid generic admin-dashboard templates, decorative icon grids, gratuitous glassmorphism and AI-generated-looking filler.
- Do not replace working product flows merely to make a screen look different.

## Design loop

1. Identify the user, job, decision and primary action.
2. Inspect the existing component system, responsive breakpoints, design tokens and adjacent screens.
3. Build the smallest complete interaction, not a static mock that hides required states.
4. Cover loading, empty, error, success, permission-denied and long-content states.
5. Check keyboard navigation, visible focus, labels, contrast, touch targets and screen-reader semantics.
6. Respect `prefers-reduced-motion`; motion must communicate hierarchy or state, not delay work.
7. Test narrow mobile, tablet and desktop layouts. Test worst-case content: long names, translated labels, large counts, empty data and small screens.
8. Verify performance: avoid layout shifts, expensive render loops and animation of layout properties where transform/opacity suffice.

## Motion and visual review

Use motion sparingly and consistently. Prefer clear easing, short purposeful transitions and coherent choreography. Avoid animating every element, scroll-jacking, autoplaying sound and motion that blocks input. Provide a reduced-motion equivalent.

## Acceptance

A UI change is not complete because it compiles. Verify the actual rendered screen and interaction when browser tooling is available. Record viewport, route, state and evidence. Do not claim a visual check if only source code was inspected.
