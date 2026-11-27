# Avenize Brand Mark System

## Approved Connected-A mark — November 2026

The canonical Avenize mark is the **four-part Connected-A geometric symbol** supplied and approved by the brand owner in November 2026.

The mark consists of four interlocking rounded geometric planes. Their alignment, proportions, contours and black negative-space channels are part of the identity and must not be redrawn, rearranged, simplified into a different symbol, or replaced by icon-library geometry.

The production vector assets are traced from the supplied square social-media mark and shared through:
- `src/components/AvenizeMark.tsx` — shared web/app component
- `public/logo.svg` — canonical public, metadata and app-icon mark
- `public/brand/avenize-mark.svg` — brand asset
- `public/brand/avenize-mark-mono.svg` — single-colour variant

## Canonical palette

- Electric Lime: `#D8F45B` — signature brand colour
- Platinum Silver: `#C4C9CC` — supporting metallic colour
- Champagne Gold: `#C6A56A` — premium accent
- Obsidian: `#111410` — dark brand ground

The four-piece brand treatment uses lime as the dominant colour, silver as the secondary piece and gold as a restrained premium piece. The wordmark remains white on dark brand lockups; the descriptor uses platinum silver.

Use the CSS tokens `--av-mark-lime`, `--av-mark-silver` and `--av-mark-gold`. Metallic colours are identity accents only; they must not replace success, warning, danger, finance-state or other semantic colours.

## Variants

- **Brand:** Connected-A in lime, silver and gold.
- **Mono:** all four pieces use `currentColor` for one-colour contexts.
- **Favicon/app icon:** Connected-A on an Obsidian ground.
- **Customer logo:** custom logos stored in `branding.logo_url` remain customer-owned and must never be replaced by the Avenize mark.

## Implementation rule

All first-party Avenize product surfaces must consume `AvenizeMark` or the canonical SVG assets. Do not recreate the mark with ad-hoc CSS, text, icon-library geometry or retired logo paths.

Any change to the mark's geometry requires explicit brand-owner approval. Colour refinements may use the existing four-part geometry and approved palette roles.
