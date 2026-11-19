# Avenize master mark system

**Status:** Approved source-of-truth artwork  
**Effective:** 2026-11-18

## Master symbol

The canonical Avenize symbol is the supplied four-part geometric artwork. Its four original pieces and their relationships are immutable.

- Do not redraw or approximate the geometry.
- Do not stretch, skew, rotate, rearrange, crop, or independently animate any of the four pieces.
- Do not replace it with the old three-plane layered mark, a letter A, or icon-library geometry.
- Product and marketing surfaces must consume the master artwork through `AvenizeMark` or the canonical asset wrappers.

The supplied four-part artwork is the geometry authority. `public/brand/avenize-master-mark.png` is the transparent runtime export derived from that approved source; its four-piece geometry and Electric Lime fill are preserved without reconstruction. The original supplied reference remains in the brand reference library.

## Final identity palette

- **Obsidian:** `#08070C`
- **Electric Lime:** `#C9FA00`
- **Soft White:** `#F5F5F0`

On Obsidian, use the Electric Lime symbol and Soft White wordmark/supporting line. Light-surface variants may use the approved monochrome treatment; do not invent new accent colours.

## Wordmark and lockups

- Wordmark: lowercase **avenize**.
- Supporting line: **Business, in sync.**
- Approved lockups: horizontal, vertical and symbol-only.
- Preserve the original symbol-to-wordmark proportions and clear space.

## Intersection Reverb

Intersection Reverb is a separate visual-effect layer, not part of the logo artwork. It may be used in the first-arrival splash, preloader and selected marketing moments:

- subtle concentric reverb waves;
- fine cut-through paths;
- a luminous Electric Lime intersection point.

Effects may pass around or behind the master symbol. They must never alter its four original shapes or reduce legibility.

## Motion and accessibility

- Balanced brand personality and restrained motion.
- First-arrival sequence: emergence, formation, resonance and arrival.
- Target duration is 1–1.5 seconds only when startup initialization needs it; yield immediately when the application is ready.
- Returning users should not repeatedly receive the full arrival sequence.
- Respect `prefers-reduced-motion`; use a static master mark and accessible status.
- No fake progress percentages, artificial wait, or full-screen loaders for ordinary route changes.

## Customer-brand boundary

Custom business logos stored in `branding.logo_url` are customer branding and must never be replaced by the Avenize master mark.
