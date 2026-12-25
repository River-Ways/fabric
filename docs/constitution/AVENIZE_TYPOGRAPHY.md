# avenize typography v2

The typography system has three roles and resilient fallbacks.

## Families
- Display/editorial: Fraunces, then Newsreader, then system serif.
- Interface/body: Plus Jakarta Sans, then Inter, then system sans-serif.
- Numeric/technical: JetBrains Mono, then system monospace.

## Roles
- Display: 600–700, restrained tracking and generous line-height.
- Heading: 600–700.
- Body: 400–500.
- UI labels and controls: 500–600.
- Numeric/financial data: tabular figures where alignment matters.
- Technical: monospace only where code, identifiers or technical values benefit.

## Implementation and licensing
The CSS stacks are resilient fallbacks, not proof that each named family is bundled. Before adding a font package, verify its license, package provenance, lockfile integrity, supported scripts and build output. Prefer self-hosted font files where they can be bundled and tested. Never load an external font service without an explicit privacy and performance review.

## Quality checks
Test NGN, USD, EUR and GBP; percentages; dates; long numbers; translated labels; mixed scripts; and narrow mobile layouts. Confirm that fallback fonts preserve hierarchy and prevent clipping.
