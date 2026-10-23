# Avenize brand mark system — selected neon-lime identity

**Selected reference:** October 2026 `Avenize Brand Identity Style Guide`, second logo
shown in the logo reconciliation discussion. The selected identity is the rounded
**four-part connected neon-lime symbol on Obsidian**, not the old stacked navy/blue
mark and not the architectural A-frame.

## Canonical palette

- Obsidian background: `#0B0F0D`
- Electric Lime: `#D9F319`
- Lime gradient: `#D8F45B` → `#D9F319` → `#EEFF4B`
- Text on Obsidian: near-white `#F5F5F0`

The icon is a *logo*, not a permission model or tenant theme. The application's
neutral UI text and controls retain accessible foreground contrast. Avoid using
neon-lime as body text on white backgrounds.

## Source of truth and variants

The four connected panel path contours in `public/brand/avenize-mark.svg` must
match `src/components/AvenizeMark.tsx` exactly. `scripts/check_design_skill_stack.mjs`
enforces geometry and token parity.

- `AvenizeMark variant="brand"`: icon with Obsidian rounded tile for light app
  headers, auth cards and navigation.
- `variant="inverse"`: neon-lime only, for dark signup hero and marketing panels.
- `variant="mono"`: currentColor only, accessible monochrome treatment.
- `public/logo.svg`, `public/favicon.svg`: Obsidian tile + lime mark.
- `public/brand/avenize-maskable.svg`: full-bleed dark canvas with mark inside
  adaptive icon safe zone.
- `public/apple-touch-icon.png`, `public/icons/icon-{192,512}.png`:
  real matching raster assets, verified by size and signature.
- `scripts/generate-mobile-assets.mjs`: regenerate native Android launchers,
  splash art, and web icons after geometry changes; review results before merge.

## Guardrails

All *first-party* Avenize surfaces must use the shared component or static logo
assets. Do not inline old blue geometric paths or the 'A' letter as a substitute.

**Tenant branding remains customer-owned.** Never overwrite an uploaded
`branding.logo_url`, `branding.logo_dark_url` or tenant theme just to update the
first-party app identity.

No production, native store release, or paid-ads approval follows automatically
from committing artwork. Verify small-size legibility, auth/navigation surfaces,
manifest installation and social preview before deployment.
