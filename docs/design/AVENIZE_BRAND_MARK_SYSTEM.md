# Avenize Wordmark System

## Canonical identity

The approved Avenize identity is a **lowercase text-only wordmark: `avenize`**. There is no standalone symbol, icon, monogram, badge, geometric mark or decorative logo lockup.

The wordmark uses Plus Jakarta Sans Variable, a strong but calm weight, tight letter spacing and Forest brand color. It may use currentColor in monochrome contexts.

## Color and type

- Forest `#12372A` — default wordmark and primary brand color.
- Parchment `#F5F1E6` — reverse wordmark on Forest surfaces.
- Plus Jakarta Sans Variable — wordmark and product UI.
- Fraunces Variable — editorial display.
- JetBrains Mono Variable — technical and numeric contexts.

## Implementation

All first-party product surfaces use the `AvenizeMark` wordmark component or the canonical text-only SVG wordmark assets. Do not add an icon, initial, shape or badge beside the wordmark.

Custom business logos stored in `branding.logo_url` remain customer branding and must never be replaced by the Avenize wordmark.

## Accessibility

- Use `aria-label="Avenize"` when the wordmark is the only accessible brand label.
- Hide repeated decorative wordmarks from assistive technology when a parent link already has an accessible label.
- Keep the visible wordmark lowercase.
