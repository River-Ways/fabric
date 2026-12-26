# Avenize Wordmark Constitution

## Canonical identity

The Avenize identity is the lowercase, text-only wordmark:

**avenize**

It is not accompanied by a geometric symbol, stacked planes, monogram, mascot, or decorative icon. Use the wordmark as a single typographic object. Keep the exact lowercase spelling.

## Typography

- Display / wordmark role: Fraunces, with Newsreader and Georgia fallbacks.
- Product interface: Plus Jakarta Sans, with Inter and system UI fallbacks.
- Numeric / metadata: JetBrains Mono, with system monospace fallbacks.
- Wordmark colour: forest green on light surfaces; currentColor for monochrome/inverse contexts.
- Do not uppercase, add a slogan lockup, or append an icon.

The font families are currently declared as CSS stacks. Their self-hosted font assets and lockfile dependencies must be installed and verified before claiming the exact typefaces are being rendered in production.

## Asset and component contract

- `AvenizeMark` remains as a compatibility component name, but it renders the text-only wordmark.
- `public/logo.svg`, `public/favicon.svg`, and the files under `public/brand/` must contain the wordmark only.
- Customer-provided logos in `branding.logo_url` remain customer branding and must never be replaced with Avenize's wordmark.
- Do not create alternate icons or geometric marks in page-level components.

## Release acceptance

- No geometric Avenize symbol in first-party web or mobile UI.
- Wordmark is lowercase and text-only at auth, shell, marketing, checkout and PWA surfaces.
- Light, dark and monochrome contexts preserve legibility without introducing a second logo.
- All assets, app metadata, tests and design gates agree with this constitution.
