# Avenize Wordmark System

## Approved identity

The product wordmark is **avenize**: lowercase text only, with no standalone icon, letterform badge, geometric symbol or decorative mark beside it.

The wordmark is set in the approved display typeface, Fraunces Variable, with tight tracking and a calm, confident weight. The wordmark inherits its colour from the surrounding surface:

- Forest `#12372A` on parchment and light surfaces.
- Parchment `#F5F1E6` on forest and dark surfaces.
- Obsidian `#101614` for primary text.
- Slate `#55615C` for secondary text.
- Emerald `#0F7A55` for success and progress.
- Solar Gold `#D9A21B` for selected accents.

## Lockup rules

- Use the lowercase wordmark by itself in navigation, marketing, authentication, onboarding and product-shell surfaces.
- Do not place a symbol, initial, icon-library glyph or decorative shape beside or above the wordmark.
- Do not render the wordmark in uppercase.
- Do not duplicate the wordmark with a second adjacent “Avenize” text label.
- Customer-owned logos in `branding.logo_url` remain customer branding and must never be replaced by the Avenize wordmark.

## Implementation

`src/components/AvenizeMark.tsx` is retained as a compatibility import for existing screens, but it renders only the lowercase text wordmark. New code should treat it as the canonical wordmark primitive.

`public/logo.svg` and the compatibility brand SVG paths are text-only wordmark assets. They contain no geometric paths or standalone symbol.

## Governance

The design-skill and brand-constitution checks enforce lowercase text, the approved typeface and palette, and the absence of the retired standalone mark. Any future identity change must update the canonical primitive, static assets, mobile assets and checks together.
