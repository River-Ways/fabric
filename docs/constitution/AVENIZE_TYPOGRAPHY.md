# Avenize Typography v2 — governed by Brand Constitution v4

The active type direction is defined by [AVENIZE_BRAND_CONSTITUTION.md](AVENIZE_BRAND_CONSTITUTION.md).

## Roles
- Product/UI: Inter, self-hosted from the existing bundled font asset.
- Editorial display: Fraunces or Newsreader is the intended direction; system serif is the temporary fallback pending a bundled, licensed font.
- Technical/data: system monospace pending a bundled JetBrains Mono font.

Use one selected, bundled and verified family per role in the shipped runtime. System fallbacks are resilience only, not evidence that a font has been bundled. Do not load Hanken Grotesk, Geist or Google Sans as Avenize's canonical product typography.

## Verification
Test Latin Extended and supported scripts, NGN/USD/EUR/GBP, percentages, dates, large numbers, long translated labels, mobile wrapping, accessibility and font-loading failure. Do not declare typography migration complete until the selected font files are self-hosted and browser-tested.
