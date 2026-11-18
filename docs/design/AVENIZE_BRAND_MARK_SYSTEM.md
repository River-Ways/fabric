# Avenize Brand Mark System

## Canonical mark — Avenize v4

The approved Avenize mark is the **layered structural stack**. Preserve this geometry across the product, marketing site, mobile assets and customer communications.

It uses three geometric planes:

1. **Obsidian upper plane** — business foundation and structure.
2. **Electric Lime middle plane** — movement, value flow and energy.
3. **Obsidian lower plane** — connected operating structure.

The stacked planes are deliberately simple so the symbol remains recognizable without the wordmark at favicon and app-icon scale. This is a temporary production mark, not a declaration that the final long-term Avenize identity has been approved.

## Canonical mark colors

- Obsidian: `#171D20`
- Electric Lime: `#C6F36A`
- Mist: `#F4F6F1`

The legacy CSS variable names `--av-mark-navy`, `--av-mark-blue` and `--av-mark-cyan` are retained for compatibility, but resolve to Obsidian, Obsidian and Electric Lime respectively.

Use the CSS tokens `--av-mark-navy`, `--av-mark-blue` and `--av-mark-cyan` in product UI. Do not use the temporary mark's accent colors as a replacement for the broader module color taxonomy.

## Variants

- **Brand:** navy + blue/cyan accent; preferred for marketing, navigation and brand surfaces.
- **Mono:** currentColor; preferred when the surrounding interface controls color or when a single-color mark is required.
- **Favicon/app icon:** white field with the structural symbol for small-size legibility.

## Lockups

The symbol can appear:

- by itself as the product/app icon;
- beside the Avenize wordmark in navigation and marketing;
- above the wordmark in centered/stacked compositions.

The symbol is the primary recognition device. The wordmark is not required for recognition at app-icon or favicon scale.

## Implementation rule

All first-party Avenize product surfaces must consume `AvenizeMark` or the canonical SVG assets. Do not recreate the mark with ad-hoc CSS, text, icon-library geometry or old logo paths.

Custom business logos stored in `branding.logo_url` are customer branding and must never be replaced by the Avenize mark.

## Brand-governance rule

This is the canonical Avenize v4 mark. Any future identity change must be approved through brand governance and delivered through the shared mark primitive and canonical SVG assets.
