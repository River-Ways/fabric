# Avenize implementation standard

**Authority:** Subordinate to [AVENIZE_CONSTITUTION.md](./AVENIZE_CONSTITUTION.md).

This file translates the constitution into implementation guidance. It is not a second brand or design authority. If guidance here conflicts with the constitution, the constitution wins.

## Implementation rules
- Use the canonical Avenize token and component systems; do not introduce parallel palettes, typography, spacing, radius, shadow or motion systems.
- The brand direction is **The Home of Human Progress**, with green as the leading identity colour. Use only approved token values; do not invent local shades.
- Design for the actual audience, role, business context, enabled modules and permissions. Never assume all users need the same navigation or workflow.
- Make each screen answer: where am I, what matters, and what can I do next?
- Prioritize meaningful business objects and their relationships over decorative dashboard widgets.
- Design mobile deliberately. Verify touch, safe areas, keyboard behavior, reflow and dense-data transformations.
- Implement meaningful loading, first-use, empty, success, error, partial, offline, permission and recovery states.
- Meet WCAG 2.2 AA, including keyboard access, visible focus, accessible names, contrast, zoom/reflow and reduced motion.
- Prefer existing shared components. New primitives need a documented gap and reusable contract.
- External references are research inputs, never authorities. Extract principles; do not copy identities or exact compositions.

## Required review evidence
For each material UI change, record the affected routes/components, viewport coverage, automated checks, accessibility checks, browser evidence, known gaps and approved exceptions. A skipped or unverified check is not a pass.

## Definition of done
A UI change is done only when it satisfies the constitution, uses approved tokens/components, handles relevant states, passes the constitution gates and has been reviewed in a real browser at representative viewports.
