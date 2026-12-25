# Avenize Typography v2 — governed by Brand Constitution v4

The active type system is defined by [Avenize Brand Constitution v4](AVENIZE_BRAND_CONSTITUTION.md).

## Roles

- **Display and editorial:** Fraunces Variable.
- **Product/UI and body:** Plus Jakarta Sans Variable.
- **Technical/data:** JetBrains Mono Variable.

The three variable font packages are pinned in `package.json`, imported by `src/main.tsx`, and bundled locally. No Google Fonts or third-party font CDN requests are permitted.

## Runtime rules

- Use Plus Jakarta Sans for product UI, navigation, forms and body copy.
- Use Fraunces for editorial display moments and the lowercase wordmark.
- Use JetBrains Mono only where a monospaced distinction improves comprehension.
- Use tabular numerals for financial and aligned numeric data.
- Do not use Hanken Grotesk, Geist, Google Sans or Inter as canonical runtime families.
- System fonts are last-resort fallbacks only.

## Verification

Test Latin Extended and supported scripts, NGN/USD/EUR/GBP, percentages, dates, large numbers, long translated labels, mobile wrapping, accessibility and font-loading failure. Do not declare typography complete unless the approved self-hosted fonts load in the shipped browser build.
