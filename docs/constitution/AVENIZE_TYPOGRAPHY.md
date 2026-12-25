# Avenize Typography Constitution

## Canonical roles

- **Display / wordmark:** Fraunces, with Newsreader and Georgia fallbacks.
- **Product interface:** Plus Jakarta Sans, with Inter and system UI fallbacks.
- **Numeric / technical metadata:** JetBrains Mono, with system monospace fallbacks.

## Implementation status

The role-based font stacks are declared in `src/styles/avenize-brand-final.css`. The font families are not yet installed as self-hosted runtime assets. The previous Hanken Grotesk dependency and import have been removed from active application imports, but package and lockfile cleanup plus bundled font installation still need a verified dependency update.

Do not claim the named fonts render in production until packages are added, lockfiles are regenerated, font CSS is imported, browser tests confirm the faces load, and numeral, NGN, USD, EUR, GBP, multilingual and mobile wrapping checks pass.

## Roles and hierarchy

- Display: 600–700, restrained tracking.
- Heading: 600–700.
- Body: 400–500.
- UI labels: 500–600.
- Numeric/financial data: tabular and lining figures where alignment matters.
- Technical metadata: monospace only where it improves scanning.

Use sentence case. Never force a Latin font to cover unsupported scripts; use script-appropriate fallbacks and visual QA.
