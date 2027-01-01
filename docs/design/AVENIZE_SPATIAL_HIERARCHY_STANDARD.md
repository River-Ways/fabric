# Avenize Spatial Hierarchy Standard

**Status:** Active implementation standard  
**Scope:** Shared product UI foundations and incremental screen migration  
**Authority:** Avenize Design Constitution and existing canonical token system

## Purpose

Use spatial relationships to communicate grouping and hierarchy before users need to read every label. Prefer consistent spacing and clear grouping over decorative borders or one-off layout adjustments.

## Canonical semantic tokens

| Token | Value | Meaning | Typical use |
|---|---:|---|---|
| `--av-space-inside` | 8px | Closely coupled items | Icon + label, avatar + name, stacked Kanban cards |
| `--av-space-between` | 12px | Sibling items | Grid gutters, Kanban columns, related controls |
| `--av-space-around` | 16px | Content inset | Card padding, list/table edge inset |
| `--av-space-apart` | 24px | Distinct groups | Section breaks, month groups, calendar half-hour scale |
| `--av-space-row-dense` | 40px | Dense row baseline | Compact data-table rows |
| `--av-size-anchor` | 48px | Structural anchor | Navigation launcher and square anchor geometry |
| `--av-calendar-hour` | 48px | Calendar time scale | One hour of vertical calendar space |
| `--av-calendar-half-hour` | 24px | Calendar time scale | Thirty minutes of vertical calendar space |

These semantic aliases map to the existing Avenize 4px grid and do not create a competing token system.

## Relationship rules

1. Inside a component, use the smallest spacing that keeps tightly related content legible.
2. Between sibling components, use a wider gap than the internal item gap.
3. Around a component, provide enough inset to separate content from its boundary.
4. Apart, separate distinct groups or sections more strongly than sibling items.
5. Use row height and calendar scale tokens only for their named geometry; do not treat a 48px calendar hour as a universal component height.
6. Prefer existing spacing tokens and shared components over literal values.

## Responsive and accessibility rules

- Preserve the same grouping relationships across breakpoints; adjust columns and composition rather than compressing every gap indiscriminately.
- On narrow screens, reflow grids and tables intentionally. Avoid horizontal page overflow; use a prioritized list or an explicitly scrollable table where appropriate.
- A 40px dense row is a layout baseline, not permission to create 40px interactive targets. Interactive controls must meet the applicable WCAG 2.2 AA target-size requirement or its spacing exception; aim for at least 44px where practical.
- Keep focus indicators, labels, keyboard behavior, status communication and screen-reader structure intact.
- Respect reduced-motion preferences. Spacing changes must not depend on animation to communicate grouping.
- Long labels, localization, zoom and text enlargement must not clip or overlap content.

## Available CSS primitives

The canonical brand stylesheet exposes opt-in primitives:

- `.av-gap-inside`
- `.av-gap-between`
- `.av-gap-apart`
- `.av-inset-around`
- `.av-list-row`
- `.av-icon-label`
- `.av-anchor-48`
- `.av-calendar-hour`
- `.av-calendar-half-hour`

These are migration primitives, not a mandate to blanket-apply classes to every element. Use the semantic token directly in component styles when a dedicated shared component is the better fit.

## Migration and verification

1. Audit the existing component and page before changing it.
2. Migrate shared primitives first: cards, list rows, tables, grids, navigation, calendar and Kanban.
3. Preserve existing product behavior, data density and permission states.
4. Verify desktop, tablet and narrow mobile layouts, including zoom and long content.
5. Test keyboard focus and touch target sizes.
6. Run the repository's typecheck, lint, build and relevant browser/visual checks.
7. Record exceptions with owner, scope, reason and expiry; do not silently introduce arbitrary spacing.

A screen is not certified merely because it uses these tokens. It must retain clarity, accessibility, responsive behavior and functional correctness.
