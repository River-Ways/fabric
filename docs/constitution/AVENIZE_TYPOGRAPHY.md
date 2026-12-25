# Avenize Typography v2

**Status:** Current bundled typography — Fontsource 6.0.0, SIL Open Font License (OFL-1.1).

## Family stacks
- Display/editorial: Fraunces Variable, Fraunces, Newsreader, Georgia, serif.
- Product/body: Plus Jakarta Sans Variable, Plus Jakarta Sans, Inter, ui-sans-serif, system-ui, sans-serif.
- Technical/numeric: JetBrains Mono Variable, JetBrains Mono, ui-monospace, SFMono-Regular, Consolas, monospace.

The canonical CSS tokens declare these stacks. Variable font files are bundled from the three Fontsource packages and loaded locally. No third-party font host is loaded by the app.

## Bundling and verification
The three preferred variable families are bundled with OFL-1.1 licensing. Browser font-load assertions remain part of CI acceptance.

Before any font package is added, verify its exact family, version, license, script coverage, lockfile integrity and rendered behavior. Test NGN, USD, EUR, GBP, percentages, dates, long translated labels, dense tables, mobile wrapping and supported scripts.

## Hierarchy
- Display: 600–700, restrained tracking.
- Headings: 600–700.
- Body: 400–500.
- UI labels: 500–600.
- Financial data: tabular figures.
- Technical values: mono only where it improves legibility.

This document replaces the Hanken-era typography specification.
