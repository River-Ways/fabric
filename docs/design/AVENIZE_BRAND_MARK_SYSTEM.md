# Avenize Brand Mark System

**Status:** Approved identity hierarchy, effective 28 December 2026  
**Authority:** `AVENIZE-BRAND-CONSTITUTION.md`

## 1. Identity hierarchy

Avenize has two coordinated identity assets with different jobs:

1. **Primary wordmark:** the lowercase text-only `avenize` wordmark. This is the primary marketing and public identity. Do not prepend, append or permanently lock an icon to the wordmark.
2. **Secondary app mark:** the approved lowercase `a` wave monogram. It is used for the app icon, favicon, PWA/native launcher, watch icon and selected secondary brand placements. It is not the primary marketing logo.

The primary wordmark and secondary app mark must never compete for the same role.

## 2. Approved app mark artwork

The approved app mark is the uploaded lowercase `a` form with integrated rising waves:

- **Dark variant:** forest background, parchment letterform, emerald wave channel and restrained solar-gold detail.
- **Light variant:** parchment background, forest letterform, emerald wave channel and restrained solar-gold detail.

Canonical web assets:

- `public/brand/avenize-mark-dark.svg`
- `public/brand/avenize-mark-light.svg`

The SVG wrappers preserve the approved uploaded artwork. Do not redraw, approximate, trace, recolour, distort, add a halo, add a gradient, or replace the approved wave geometry. Do not restore the retired three-plane navy/blue/cyan mark.

## 3. Canonical colours

The mark uses the same brand constitution as the product:

- Forest: `#12372A`
- Parchment: `#F5F1E6`
- Emerald: `#0F7A55`
- Solar gold: `#D9A21B`

The approved artwork is not permission to introduce blue, cyan, violet or rainbow accent colours into the Avenize identity.

## 4. Variants and placement

- **Wordmark:** use the lowercase text-only `avenize` lockup on marketing headers, public pages, documents and brand communications.
- **Dark app mark:** use on suitable light/neutral surfaces and as the standard browser/PWA app icon.
- **Light app mark:** use on dark or forest-led surfaces where the dark variant would not provide sufficient contrast.
- **Monochrome wordmark:** `public/brand/avenize-mark-mono.svg` is a one-colour wordmark asset; it is not a replacement for the full-colour app mark.

Use the shared `AvenizeMark` component for in-app mark placements. Do not recreate the mark with ad-hoc CSS, text, icon-library geometry or inline paths.

## 5. Platform consistency

The same approved app mark must be used for web, browser favicon, PWA, Android launcher and iOS app icon. Platform exports may differ in size and safe-area treatment, but must preserve the artwork and colour relationship.

Before release, inspect the actual browser, installed PWA, Android launcher and iOS home-screen icons at their rendered sizes. Source-file presence is not native-build certification.

## 6. Accessibility and customer branding

- Give meaningful app-mark instances an accessible label; hide purely decorative instances from assistive technology.
- Do not use the app mark as a substitute for the text wordmark in contexts where the brand name must be read.
- Customer logos stored in `branding.logo_url` are tenant-owned branding and must never be replaced by the Avenize mark.
- Do not place the Avenize mark inside a customer logo lockup unless the customer explicitly chooses that composition.

## 7. Retired treatments

The following are not approved Avenize identity assets:

- the former three-plane layered symbol;
- navy/blue/cyan mark palette;
- blue-to-violet gradients;
- decorative glow, halo or glass effects;
- uppercase `AVENIZE` wordmark;
- any invented A-symbol or substitute geometry.
