# Avenize Typography — Constitution v4

**Status:** Authoritative. Governed by `docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md`.

## Approved families

| Role | Family | Use |
|---|---|---|
| Display/editorial | Fraunces Variable | Marketing and selected high-level headings |
| Product/UI/body | Plus Jakarta Sans Variable | Default app, public pages, forms, navigation and body copy |
| Technical | JetBrains Mono Variable | Code, identifiers, technical values and selected tabular data |

## Retired

Hanken Grotesk, Inter, Geist, Google Sans and other unapproved Latin UI families are not approved for active Avenize surfaces. System fonts are emergency rendering fallbacks only, never the designed primary.

## Delivery

All three families must be self-hosted and version-pinned. Ship only the subsets required by supported languages; include each font's SIL Open Font License. No Google Fonts or third-party runtime font CDN requests. Verify the served WOFF2 assets, CSS font-face declarations and actual browser font loading on app and static public pages.

## QA

Test NGN, USD, EUR, GBP, percentages, dates, large financial values, tabular alignment, long translated labels, diacritics, and mobile line wrapping. Display type must remain readable and restrained; body copy must prioritize legibility; mono must not spread into ordinary UI.
