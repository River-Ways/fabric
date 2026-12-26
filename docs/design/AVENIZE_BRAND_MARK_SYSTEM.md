# Avenize Brand Identity System

## Canonical identity

Avenize uses a lowercase, text-only wordmark: **avenize**.

The wordmark is the sole Avenize brand identifier across web, app, mobile, documents, marketing and product surfaces. Do not render a separate icon, monogram, geometric symbol, stacked-plane mark or decorative glyph as the Avenize logo.

## Canonical visual constitution

The authoritative palette and typography are defined only in:

- `docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md`
- `src/styles/avenize-design-constitution.css`

The identity uses forest green `#12372A`, parchment `#F5F1E6`, obsidian `#101614`, slate `#55615C`, emerald `#0F7A55`, and solar gold `#D9A21B`.

Typography is Fraunces / Newsreader for editorial expression, Plus Jakarta Sans for interface text, and JetBrains Mono for technical data.

## Wordmark implementation

- Web component: `src/components/AvenizeMark.tsx`.
- Primary public SVG: `public/logo.svg`.
- Brand wordmark SVG: `public/brand/avenize-mark.svg`.
- Monochrome wordmark SVG: `public/brand/avenize-mark-mono.svg`.

The component name is retained for compatibility, but it renders text only. The `brand` variant uses the forest primary; the `mono` variant inherits `currentColor`.

## Usage rules

- Render the exact lowercase word `avenize`.
- Keep the wordmark typographic; do not add a surrounding badge, icon, monogram, geometric mark or gradient.
- Preserve sufficient clear space and contrast.
- Customer-provided business logos remain customer assets and must not be replaced by the Avenize wordmark.
- Do not revive old navy, electric-blue, cyan, Hanken, Inter, Geist or Google Sans brand rules.

This document describes the wordmark only. The canonical design constitution remains the sole authority for all visual tokens.
