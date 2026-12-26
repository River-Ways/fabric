# Avenize Brand Mark System

## Current approved identity

The current approved Avenize artwork is supplied in two background treatments:

- `public/brand/avenize-mark-dark.jpg` — parchment, emerald and gold mark on a forest field.
- `public/brand/avenize-mark-light.jpg` — forest, emerald and gold mark on a parchment field.

These are the approved uploaded source assets. Do not redraw, recolour, crop, or substitute a previous geometric mark.

The lowercase text-only `avenize` wordmark is the primary brand lockup in navigation and public marketing. The standalone artwork is used where a symbol is required, including application icons, favicons, and compact brand placements.

## Brand palette

- Forest: `#12372A`
- Parchment: `#F5F1E6`
- Obsidian: `#101614`
- Slate: `#55615C`
- Emerald: `#0F7A55`
- Solar gold: `#D9A21B`

## Component variants

`AvenizeMark` exposes two explicit treatments:

- `dark` (default): uses the approved forest-background artwork.
- `light`: uses the approved parchment-background artwork.

The component preserves the source artwork; CSS text color does not recolour the embedded image. Select the treatment that provides sufficient contrast against the surrounding surface.

## Asset pipeline

The approved source artwork feeds generated PNG/JPEG outputs for web/PWA, Android launcher and splash assets, iOS app icon and launch-screen assets, and the social share image. Generated outputs must be produced and checked by `scripts/generate-mobile-assets.mjs` and `scripts/validate-brand-assets.mjs`.

## Implementation rules

- First-party product surfaces use `AvenizeMark` when a standalone symbol is needed.
- Keep the text-only lowercase `avenize` wordmark as the primary lockup; do not add an icon to it in the marketing header/footer.
- Custom business logos stored in `branding.logo_url` remain customer branding and must never be replaced by the Avenize mark.
- Do not reintroduce the retired navy/blue/cyan layered SVG mark or its old colour tokens.
