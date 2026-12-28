# Avenize Typography v2.0

Authority: AVENIZE-BRAND-CONSTITUTION.md v4.0 (2026-12-28)

## Approved type roles

- Editorial display: Fraunces or Newsreader.
- Interface and body: Plus Jakarta Sans or Inter.
- Technical/data: JetBrains Mono, used sparingly for code, identifiers and technical values.
- Fallbacks: every role must include robust system fallbacks; text must remain legible if preferred assets are unavailable.

## Runtime truth

The approved CSS role stacks are declared in src/styles/avenize-brand-final.css. The previous Hanken Grotesk import was removed from src/main.tsx; the old Hanken package may remain in the dependency manifest until lockfile-safe cleanup is completed, but it is not the approved product font direction. The approved Fraunces, Newsreader, Plus Jakarta Sans, Inter and JetBrains Mono font assets are not yet confirmed bundled or loaded by the app. Until that work is completed, system fallbacks are the actual runtime fonts. Never describe a family as bundled, self-hosted or loaded without bundle and browser evidence.

## Usage rules

- Use the interface sans for normal product text, controls and navigation.
- Use the editorial face selectively for display headings and narrative emphasis; never sacrifice scanability.
- Use mono sparingly for code, identifiers and technical/data contexts; use tabular figures where financial alignment matters.
- Do not force one Latin font to cover every script. Select and QA companion fonts where localization requires them.
- Test NGN, USD, EUR, GBP, percentages, dates, large numbers, long translated labels, RTL and mobile wrapping.
- Verify desktop/mobile, light/dark, focus states, variable weights and fallback behavior before certification.

## Superseded direction

Hanken Grotesk Variable, Geist-as-canonical, and California-as-an-unverified editorial direction are not active Avenize typography requirements. Historical references may remain in provenance, but no active skill, script or acceptance test may enforce them.
