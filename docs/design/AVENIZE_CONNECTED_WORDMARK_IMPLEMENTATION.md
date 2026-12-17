# Avenize Connected Wordmark — Implementation Baseline

Status: Active design implementation; no final logo artwork, typeface, or palette is approved by this document.

## Governing brand platform

- Brand: Avenize
- Brand idea: **The Home of Human Progress**
- Master tagline: **Make More Possible.**
- Product message: **See more. Understand more. Achieve more.**
- Experience principle: **Clarity in motion.**
- Audience: people who make things happen.
- Personality: human, optimistic, intelligent, creative, confident, trustworthy, inclusive, and globally relevant.
- The identity should express meaningful, measurable progress without making the product feel technical or intimidating.

## Current logo decision (latest user direction)

The primary Avenize logo is a **custom lowercase typographic wordmark: `avenize`**.

- No separate icon, emblem, monogram, or symbol beside the wordmark.
- Letterforms must be custom-developed as one coherent typographic expression.
- Explore connected joins/ligatures, shared visual transitions, consistent stroke logic, optical balance, and controlled negative space.
- The letters should feel tied together without sacrificing legibility.
- Spacing and transitions should create natural forward movement; do not add an arrow, speed lines, or a detached decorative wave.
- Do not force an A-shaped symbol.
- Do not use an unmodified off-the-shelf font as the final logo.
- The latest connected-letter direction supersedes earlier proposals for a separate open-door/unfolding symbol in the primary logo.

## Preserve earlier decisions as inputs, not discarded history

The earlier Gemini/brand work remains part of the design basis:

- The November 18, 2026 approved mark and its supplied geometry were historically authoritative. Do not silently redraw or distort that asset. The current wordmark-only decision changes the primary logo direction; it does not authorize deleting historical assets or customer-provided logos before all existing uses have been audited.
- Earlier palette: Obsidian `#08070C`, Electric Lime `#C9FA00`, Soft White `#F5F5F0`.
- Earlier supporting line: “Business, in sync.”
- December 16 brand strategy palette: Progress Plum `#39243F`, Possibility Coral `#F16B52`, Optimism Gold `#F4C95D`, Human Ivory `#F7F2EA`, Grounded Ink `#211C25`, Soft Stone `#D9D0C8`.
- The newly supplied “bogie” reference introduces a third palette direction to evaluate: deep teal/green with a fresh lime accent, plus fluidity, generous negative space, and connected rounded typography.
- None of these palette candidates is automatically the winner. Test them against the brand platform, accessibility, product legibility, distinctiveness, and multi-context performance before changing runtime tokens.
- Typography proposals from earlier work (including Hanken Grotesk Variable, Manrope Variable, and IBM Plex Mono as a technical companion) are candidates with different roles, not interchangeable decisions. The current runtime uses Hanken Grotesk Variable; do not replace it until a documented comparison and migration plan are complete. The custom wordmark type construction is a separate decision from the product UI typeface.

## Reference interpretation

Use the supplied bogie board for principles only:
- connected, rounded, human letter construction;
- confident simplicity and calm whitespace;
- movement expressed through rhythm and negative space;
- coherent brand applications across physical and digital surfaces;
- deep green/teal and lime as a palette candidate.

Do not copy its wordmark, exact letter shapes, wave device, layouts, or wellness/lifestyle positioning. Avenize must read as a global human-progress and business/work platform.

## Implementation safeguards

- Preserve workspace/customer logos supplied through `branding.logo_url`; never replace them with Avenize identity assets.
- Audit every current `AvenizeMark` use across public pages, authenticated shell, auth, mobile, favicon, and app-icon surfaces before migration.
- Do not remove or mutate the historical geometric asset until its remaining technical uses and replacement requirements are documented.
- Primary wordmark lockups must be word-only. Any technical favicon/app-icon requirement is a separate responsive asset question and must not be used to reintroduce an icon into the primary logo.
- Preserve accessibility, readable contrast, responsive behavior, reduced-motion support, and existing customer theming.
- Do not deploy, merge to main, or change production branding as part of this isolated work.

## Work sequence

1. Inventory current logo, typography, palette, metadata, and brand-constitution enforcement across all surfaces.
2. Produce and compare distinct custom wordmark constructions; select only after visual review.
3. Evaluate the three palette families (Obsidian/Lime, Plum/Coral/Gold, Teal/Green/Lime) using contrast and application tests.
4. Establish the wordmark asset and responsive word-only lockups.
5. Reconcile product UI typography separately from logo lettering; test before replacing Hanken runtime usage.
6. Implement tokens and update all brand surfaces consistently, preserving customer branding.
7. Update brand constitution and automated checks to reflect the approved identity rather than obsolete assumptions.
8. Run build, brand checks, responsive/accessibility checks, and browser verification before requesting review.

## Acceptance criteria

- The wordmark reads unmistakably as `avenize` at small and large sizes.
- Letter connections are intentional and legible; stroke weights, curves, proportions, and spacing are coherent.
- Motion is conveyed through the letterforms/spacing, not a separate icon.
- Brand strategy and messaging above remain intact.
- The selected palette passes WCAG 2.2 AA contrast checks for applicable text and controls.
- Public site, app shell, authentication, emails/metadata, and responsive surfaces use one consistent approved identity.
- Customer/workspace logos remain untouched.
- Brand constitution tests match the approved final system and pass.
- No production deployment or merge occurs without separate approval.
