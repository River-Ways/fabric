# Avenize Visual System v2

**Status:** Active implementation summary  
**Authority:** `AVENIZE-BRAND-CONSTITUTION.md` and `AVENIZE-DESIGN-CONSTITUTION.md`

## Visual thesis

Avenize is editorial clarity + operational intelligence + human warmth. The visual system is Typography + Colour + Space + Shape + Surfaces + Iconography + Data + Imagery + Motion + Density + Localization + Accessibility.

## Typography

- Display / wordmark: Fraunces / Newsreader / Georgia.
- Product UI: Plus Jakarta Sans / Inter / system UI.
- Numeric metadata: JetBrains Mono / system monospace.
- These are CSS stacks today; bundled font assets and browser verification remain outstanding.
- Preserve script-specific fallbacks and test NGN, USD, EUR, GBP, percentages, dates, dense tables and mobile wrapping.

## Colour architecture

Use forest green as the primary brand colour; obsidian and slate for depth; warm parchment and ivory for light surfaces; emerald for positive states; solar gold for restrained precision accents. Keep warning, danger and informational states semantically distinct. Colour must never be the only carrier of meaning.

## Spatial system

Canonical spacing follows a 4px base: 4 / 8 / 12 / 16 / 24 / 32 / 48 / 64 / 96 / 128. Proximity communicates business relationship.

## Density modes

- Explore: dashboard, onboarding, insights.
- Work: CRM, Projects, HR.
- Operate: Finance and dense tables.
- Focus: meetings, forms, quote creation and critical actions.

Mobile is not a smaller desktop layout; it is a focus-oriented composition.

## Surface hierarchy

Use restrained hairlines, tonal cards, soft layered shadows and consistent radii. Reserve glass and blur for short-lived floating surfaces, never as the default card treatment.

## Motion and interaction

Use approximately 120–180ms for micro-interactions and 200–280ms for overlays. Every optimistic change must have a rollback or undo path. Respect reduced motion and preserve keyboard focus.

## Data and accessibility

Use tabular numerals for money and metrics, clear source provenance for AI summaries, permission-aware context, keyboard access, visible focus and WCAG AA contrast.

## Release proof

A design-system change requires exact-SHA source review, automated tests, rendered browser checks at 390/768/1280/1440 widths, accessibility review and reduced-motion verification. Source declarations alone do not prove visual completion.
