# Avenize Typography Constitution v2.0

**Status:** Active brand implementation standard  
**Updated:** 2026-12-28  
**Authority:** `AVENIZE-BRAND-CONSTITUTION.md`

## Typeface roles

| Role | Typeface | Runtime package | Use |
|---|---|---|---|
| Editorial display | Newsreader Variable | `@fontsource-variable/newsreader@5.3.1` | Editorial headlines, major narrative statements and selected campaign moments |
| Product interface | Plus Jakarta Sans Variable | `@fontsource-variable/plus-jakarta-sans@5.3.1` | Navigation, body text, labels, controls, forms, tables and general product UI |
| Operational data | JetBrains Mono Variable | `@fontsource-variable/jetbrains-mono@5.3.1` | Financial streams, transaction references, codes, timestamps and precise telemetry |

## Runtime contract

- All three font families are self-hosted through the application bundle and pinned in the package manifest and lockfile.
- Use the semantic tokens `--av-font-display`, `--av-font-sans` and `--av-font-mono`; do not hardcode family names in feature components.
- Newsreader is not for dense operational controls or long data tables.
- JetBrains Mono is not for ordinary paragraphs or general navigation.
- Plus Jakarta Sans is the default UI family.
- System fallbacks are resilience measures, not parallel brand typefaces.
- Do not reintroduce Hanken Grotesk, Manrope, Geist or another competing primary family.

## Script coverage and QA

Use script-appropriate fallbacks where a family does not cover a required writing system. Never force one Latin font to render every language. Before certification, test:

- Latin and extended Latin, Cyrillic, Arabic and other scripts used by supported markets;
- NGN, USD, EUR and GBP symbols, percentages, dates and large numbers;
- long translated labels, dense tables and narrow mobile layouts;
- user text scaling, dark/light surfaces and reduced-motion settings.

A typography change is not certified until actual rendered output has passed multilingual and responsive QA.
