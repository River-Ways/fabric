# Avenize Colour Token Architecture 1.0
**Status:** Architecture proposal for controlled design exploration; not production-authorised
**Parent authority:** Avenize Brand Standard 1.0 and Avenize Visual Identity Standard 1.0
**Repository:** River-Ways/fabric
**Branch:** brand/pre-market-evolution-2

## 1. Purpose

Define how the green-led Avenize working palette becomes a consistent, accessible and maintainable colour system across the public website, authenticated application, documents, charts, communications and future product surfaces.

This document defines roles and relationships, not permission to replace runtime styles. The green-led palette values remain the current exploration baseline and require final evidence and explicit approval before production enforcement.

## 2. Brand palette primitives

These are the selected working primitives. Components must not consume these raw values directly where a semantic token is available.

| Primitive token | Name | Value | Intended character |
|---|---|---|---|
| `--av-color-brand-primary` | Forest Green | `#293A36` | Grounded intelligence, stability and dependable progress |
| `--av-color-brand-secondary` | Plum Plum Violet | `#514269` | Imagination, innovation and creative signature |
| `--av-color-brand-coral` | Human Coral | `#D87866` | Human warmth and expressive highlights |
| `--av-color-brand-amber` | Muted Gold | `#D8B36A` | Optimism, achievement and selected progress moments |
| `--av-color-neutral-light` | Warm Ivory | `#F3EFE7` | Welcoming light foundation |
| `--av-color-neutral-dark` | Charcoal | `#242A27` | Grounding, dark surfaces and high-contrast text |
| `--av-color-neutral-supporting` | Warm Stone | `#D8D0C7` | Supporting borders and neutral surfaces, subject to testing |

Primitive tokens are palette references, not semantic instructions. For example, amber does not mean warning, coral does not mean danger, and violet does not mean information.

## 3. Semantic token layers

Use three layers and keep the boundaries explicit:

1. **Primitive tokens:** the six palette values and separately governed functional colour primitives.
2. **Semantic tokens:** what a colour does in a context (text, surface, border, action, status, chart).
3. **Component tokens:** narrowly scoped values for controls, navigation, cards, charts and other components, mapped to semantic tokens.

A component should consume a semantic token such as `--av-action-primary-bg`, not a raw palette primitive such as `--av-color-brand-primary`.

## 4. Semantic role contract

### 4.1 Brand and action

| Semantic token | Meaning | Proposed mapping |
|---|---|---|
| `--av-brand-primary` | Core Avenize brand anchor | Forest Green |
| `--av-brand-secondary` | Creative brand expression | Plum Plum Violet |
| `--av-brand-highlight-human` | Human warmth accent | Human Coral; decorative/highlight use only unless contrast-tested |
| `--av-brand-highlight-progress` | Possibility/achievement accent | Muted Gold; decorative/highlight use only unless contrast-tested |
| `--av-action-primary-bg` | Main action background | Forest Green in light theme; theme-specific tested mapping in dark theme |
| `--av-action-primary-fg` | Text/icon on primary action | Only a verified high-contrast foreground |
| `--av-action-secondary-bg` | Secondary action background | Theme surface or a tested subtle brand tint |
| `--av-action-secondary-fg` | Secondary action text/icon | Theme text or verified brand foreground |
| `--av-focus-indicator` | Keyboard focus indicator | Dedicated contrast-tested indicator; never rely on a subtle accent |

### 4.2 Surfaces

| Semantic token | Meaning |
|---|---|
| `--av-surface-canvas` | Main application/page background |
| `--av-surface-raised` | Cards, menus and elevated content |
| `--av-surface-sunken` | Recessed areas and grouped controls |
| `--av-surface-overlay` | Dialog and overlay surfaces |
| `--av-surface-inverse` | Inverse/dark brand surface |
| `--av-border-subtle` | Low-emphasis separation |
| `--av-border-default` | Standard component boundary |
| `--av-border-strong` | High-emphasis boundary |

Warm Ivory and Charcoal anchor the light and dark themes respectively. Exact raised/sunken surface shades, border colours, overlays and dark-theme pairings must be derived and tested; do not invent additional final palette values by eye.

### 4.3 Text and icons

| Semantic token | Meaning |
|---|---|
| `--av-text-primary` | Main readable content |
| `--av-text-secondary` | Supporting content |
| `--av-text-muted` | De-emphasised but still readable content |
| `--av-text-disabled` | Disabled content; must remain distinguishable and legible |
| `--av-text-inverse` | Text on verified dark/inverse surfaces |
| `--av-icon-primary` | Primary icon colour |
| `--av-icon-secondary` | Supporting icon colour |
| `--av-icon-interactive` | Interactive icon colour |

Forest Green, Charcoal and Plum Violet are candidate foregrounds on Warm Ivory based on preliminary contrast calculations. Coral and Muted Gold must not be used as small text on Warm Ivory.

### 4.4 Functional status colours — separate system

Keep the existing semantic status concepts distinct from the brand palette:

- `--av-status-success` and `--av-status-success-soft`
- `--av-status-warning` and `--av-status-warning-soft`
- `--av-status-danger` and `--av-status-danger-soft`
- `--av-status-info` and `--av-status-info-soft`
- `--av-status-neutral` and `--av-status-neutral-soft`

These roles communicate real states and must be selected for clarity, contrast, colour-vision accessibility and cultural robustness. Do not map warning to Muted Gold or danger to Coral by assumption. Preserve existing status semantics during migration until a separately tested status palette is approved.

Every status must also have a non-colour cue: text label, icon, shape, pattern or other redundant signal. Do not communicate success, failure, risk, overdue state or financial health using colour alone.

## 5. Theme mapping

### 5.1 Light theme

- Canvas foundation: Warm Ivory.
- Main text: Charcoal or Forest Green, subject to tested semantic contrast.
- Primary action: Forest Green with a verified foreground.
- Secondary brand expression: Plum Plum Violet only in tested roles.
- Coral and Muted Gold: measured highlights, illustrations, badges with tested foregrounds, and decorative accents; not small text on ivory.
- Cards, borders, separators and disabled states: derived neutral values must be documented and contrast-tested.

### 5.2 Dark theme

- Grounding foundation: Charcoal.
- Forest Green and Plum Violet: candidate elevated/brand surfaces, not assumed text colours.
- Coral and Muted Gold: candidate foreground accents on dark surfaces; still test every component and state.
- Light text: must be tested against every dark surface.
- Borders, focus indicators, overlays and disabled states require separate dark-theme values.

Dark theme is not a simple inversion of light theme. It requires its own surface hierarchy, state matrix and rendered validation.

### 5.3 System theme

Respect the user's system preference unless the user explicitly selects light or dark. Changing theme must not change meaning, data values, chart series identity or workspace permissions.

## 6. Interaction-state contract

Every interactive component must define and test:
- Default
- Hover (where hover exists)
- Focus-visible
- Pressed/active
- Selected/current
- Disabled
- Loading/busy
- Invalid/error
- Success/confirmation where relevant

State changes must be perceivable without colour alone. Focus must be visible against both the component and its surrounding surface. Disabled controls must remain understandable and must not be confused with unavailable data.

## 7. Numerical and data-visualisation contract

Avenize's numbers are a core trust promise. Colour must never distort or invent meaning.

1. Keep status colours separate from categorical chart colours.
2. Use a tested categorical palette for distinct series; candidate brand hues are not automatically approved for every chart.
3. Use sequential scales only when data has a meaningful ordered magnitude.
4. Use diverging scales only when a meaningful midpoint exists.
5. Do not use red/green alone to indicate financial performance or success/failure.
6. Pair chart colours with labels, legends, shapes, line styles or direct annotations.
7. Preserve series identity across views and themes.
8. Never encode missing, unavailable or unverified values as zero.
9. Clearly distinguish actual, target, estimate, forecast and benchmark.
10. Provide accessible tabular or textual equivalents for important charts.

Required chart tokens:
- `--av-chart-series-1` through `--av-chart-series-n`
- `--av-chart-positive`, `--av-chart-negative`, `--av-chart-neutral` only where the data definition justifies them
- `--av-chart-grid`, `--av-chart-axis`, `--av-chart-label`, `--av-chart-tooltip`

The actual series values and light/dark variants remain pending chart-specific testing.

## 8. Accessibility and contrast gates

Before a token is certified:
- Text contrast must meet WCAG 2.2 AA: 4.5:1 for normal text and 3:1 for large text.
- Meaningful non-text graphics and UI component boundaries must meet applicable 3:1 contrast requirements.
- Focus indicators must be visible and meet applicable contrast and area requirements.
- Test all default and interactive states in both themes.
- Simulate common colour-vision deficiencies and inspect charts, status indicators and controls.
- Verify contrast after opacity, overlays, gradients, blending, disabled treatment and transparency are applied.
- Test on actual devices and at realistic brightness levels.

Preliminary pair calculations already recorded in the Visual Identity Standard:
- Forest Green on Ivory: 11.53:1.
- Ink on Ivory: 14.36:1.
- Plum Violet on Ivory: 5.22:1.
- Coral on Ivory: 2.66:1 — not approved for text.
- Muted Gold on Ivory: 1.84:1 — not approved for text.
- Coral on Ink: 5.41:1.
- Muted Gold on Ink: 7.80:1.

These are pair calculations, not certification of the palette or any component.

## 9. Migration principles

1. Do not globally replace hex values or broad Tailwind colour classes.
2. Do not change module-specific colours until their semantic purpose is understood.
3. Preserve functional status colours and chart meanings.
4. Inventory every current token consumer before changing a token definition.
5. Build an explicit old-token → semantic-token → new-value mapping.
6. Keep public website and authenticated app on the same brand primitives, with context-appropriate semantic surfaces.
7. Support tenant/workspace accents only through constrained, accessible, tenant-scoped tokens; never allow them to override core identity or status meaning.
8. Avoid a second CSS override layer. Fix the authoritative token source and remove contradictions only after consumer verification.
9. Maintain rollback-ready commits and visual regression evidence.
10. Do not release until independent validation and explicit approval.

## 10. Current repository baseline and known risks

Read-only inspection on `brand/pre-market-evolution-2` found:
- `src/styles/avenize-design-constitution.css` declares legacy navy/gold and legacy mark navy/blue/cyan primitives.
- `src/styles/avenize-brand.css` maps primary to the inherited navy primitive.
- `src/styles/avenize-brand-final.css` overrides primary to black and defines neutral surfaces.
- `src/styles/avenize-runtime-bridge.css` maps many legacy blue/purple/cyan utility classes into the current primary token.
- Public discovery styles contain independent neutral/green treatments.
- The existing status token concepts (success, warning, danger, info) must remain separate from the new brand accent colours.

This is a source inspection baseline, not a complete search of every code path, asset or generated style. Full consumer inventory and build/rendered verification remain open.

## 11. Certification deliverables

Before enforcement, produce:
- Complete token dictionary with primitive, semantic and component layers.
- Light/dark/system mapping tables.
- Contrast matrix for every approved pair and interactive state.
- Status colour and data-visualisation palette certification.
- Colour-vision simulation evidence.
- App, public website, mobile, desktop, document and chart specimens.
- Old-to-new token migration map and consumer inventory.
- Automated lint/check rules and visual regression baseline.
- Independent validation record and explicit approval.

**Enforcement status:** Not authorised. This architecture is a proposal for controlled design exploration, not a runtime implementation or production approval.
