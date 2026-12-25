# Avenize Typography v2

**Status:** Current preferred family stacks, not a bundled-font certification.

## Family stacks
- Display/editorial: Fraunces, Newsreader, Georgia, serif.
- Product/body: Plus Jakarta Sans, Inter, ui-sans-serif, system-ui, sans-serif.
- Technical/numeric: JetBrains Mono, ui-monospace, SFMono-Regular, Consolas, monospace.

The canonical CSS tokens declare these stacks. The first available local family is used. No third-party font host is loaded by the app.

## Bundling and verification
A font is bundled only when its licensed font files are included in the application and a browser test confirms the face loads. Do not claim that a preferred family is bundled merely because it appears in a CSS stack.

Before any font package is added, verify its exact family, version, license, script coverage, lockfile integrity and rendered behavior. Test NGN, USD, EUR, GBP, percentages, dates, long translated labels, dense tables, mobile wrapping and supported scripts.

## Hierarchy
- Display: 600–700, restrained tracking.
- Headings: 600–700.
- Body: 400–500.
- UI labels: 500–600.
- Financial data: tabular figures.
- Technical values: mono only where it improves legibility.

This document replaces the Hanken-era typography specification.
