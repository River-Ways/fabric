# Avenize Brand Mark System

## Canonical mark — Avenize Design System 2.0

The approved Avenize symbol is the **four-part geometric mark**. Its connected panels express connection, direction, continuity and progress. Preserve this geometry and its proportions across the product, marketing site, mobile assets and customer communications.

The mark does not need to depict an avenue or the letter A literally. Recognition comes from the consistent four-part construction and its disciplined use.

## Canonical colors

- **Obsidian:** `#08070C` — structural brand foundation and app tile
- **Electric Lime:** `#C9FA00` — signature mark and signal accent
- **Mist:** `#F4F6F1` — neutral light canvas

Use the shared CSS tokens `--av-mark-obsidian` and `--av-mark-lime`. Pair Electric Lime with Obsidian for readable text and controls. Do not introduce gold, navy, blue, cyan or decorative gradients into the Avenize mark.

## Variants

- **Brand:** Obsidian tile with the Electric Lime four-part mark; preferred for app icons and primary brand surfaces.
- **Inverse:** Electric Lime mark without a tile, only on a sufficiently dark surface.
- **Mono:** `currentColor`, for contexts requiring a single-colour mark.

Keep the same geometry in every variant. Variants change colour treatment, not the mark itself.

## Lockups

The symbol may appear:
- by itself as the product or app icon;
- beside the Avenize wordmark in navigation and marketing;
- above the wordmark in centered or stacked compositions.

The symbol can stand alone at favicon and app-icon scale when the canonical asset provides adequate contrast.

## Implementation

All first-party Avenize product surfaces must use the shared `AvenizeMark` component or canonical SVG assets. Do not recreate the symbol with ad-hoc CSS, icon-library geometry or text.

Keep these assets aligned:
- `src/components/AvenizeMark.tsx`
- `public/brand/avenize-mark.svg`
- `public/logo.svg`
- `public/favicon.svg`
- native app icon and splash assets

Customer logos stored in `branding.logo_url` are workspace branding. They must remain separate from, and must never replace, the Avenize product mark.

## Brand governance

The four-part construction is the current approved production mark. Any future change to its geometry must be explicitly approved through brand governance and delivered together through the shared component and all canonical assets. A branch-specific alternative must not establish a competing mark.
