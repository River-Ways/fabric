# avenize wordmark system v4

The identity is a lowercase text-only wordmark: **avenize**.

## Rules
- Do not use a standalone symbol, abstract mark, monogram, stylized A, road motif or gradient geometry.
- Use forest `#12372A` or obsidian `#101614` on parchment/light surfaces.
- Use parchment `#F5F1E6` on forest/dark surfaces.
- Keep the wordmark lowercase, undistorted and readable.
- Browser, PWA and native surfaces use the same wordmark. Do not create a separate launcher icon identity.
- The text wordmark is not a substitute for accessible product labels; interactive controls still require accessible names.

## Implementation
- React component: `src/components/AvenizeMark.tsx`.
- Public wordmark: `public/logo.svg`.
- Favicon: `public/favicon.svg`.
- Monochrome wordmark: `public/brand/avenize-mark-mono.svg`.
- Mobile asset generation: `scripts/generate-mobile-assets.mjs`.

This document replaces the retired geometric mark and navy/blue/cyan palette rules.
