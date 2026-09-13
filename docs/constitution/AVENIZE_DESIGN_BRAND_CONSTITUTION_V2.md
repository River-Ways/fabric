# Avenize Design & Brand Constitution v2 — Zero Drift

**Status: NORMATIVE · RELEASE-BLOCKING**

This is the governing law for Avenize visual identity, UI/UX, interaction,
accessibility and customer-branding behavior. It supersedes weaker
baseline-only interpretations of prior design checks.

## 1. Experience

Avenize is one Business Operating System: calm, intelligent, precise,
purposeful and easy to understand. Users should not need to understand
internal product architecture to complete a job.

Every screen must answer: **Where am I? What matters? What can I do? What just
happened? What should I do next?**

Decision surfaces follow:
`DATA → SIGNAL → INSIGHT → WHY → RISK/OPPORTUNITY → RECOMMENDATION → ACTION → OUTCOME`.

## 2. Avenize brand and logo

`src/components/AvenizeMark.tsx` is the canonical Avenize mark. Reuse it;
do not redraw, approximate, replace it with emoji, or create ad-hoc logo art.
The mark is an SVG using `currentColor`, so it can inherit approved brand
tokens without forcing legacy Avenize blue.

The canonical mark is required on core Avenize-branded surfaces, including the
application shell and authentication entry points. Customer-supplied logos may
be used on customer-brand surfaces, but customer branding does not replace
Avenize's canonical identity where the Avenize mark is required.

Customer branding is token-level theming: it may change approved accent tokens,
logo asset and brand surfaces, but never component geometry, typography,
spacing, interaction behavior or accessibility requirements.

## 3. Visual law

- Avenize chrome is black/near-black and white/neutral-first.
- Application UI colors resolve through approved `--av-*` semantic tokens.
- Company colors enter through the branding token layer only.
- Legacy blue/indigo/violet/purple utility colors are prohibited unless an
  explicitly documented semantic token requires them.
- Hard-coded UI hex/rgb/hsl colors are prohibited in `src/pages`,
  `src/components`, `src/lib`, and `src/hooks`; token declaration files are
  the approved source of literal values.
- Use the canonical typography, 4px spacing rhythm, radius/elevation tokens,
  Lucide icons and responsive layout primitives.
- Avoid card soup, arbitrary spacing, bespoke component geometry and icon soup.

## 4. Interaction law

There is one interaction language. Shared controls must have consistent hover,
focus, pressed, selected, disabled, loading, success and error states.
Extend canonical components instead of creating duplicates.

Async actions communicate state. Destructive actions provide appropriate
confirmation/reversal protection. Native `alert`, `confirm` and `prompt` are
prohibited in product UI.

## 5. State law

Meaningful surfaces handle applicable loading, empty, no-results, error,
success, disabled and permission-restricted states. Prefer canonical `Skeleton`,
`EmptyState`, `ErrorBoundary`, `Toast`, `RepresentationEngine` and approved
intelligence components.

## 6. Accessibility and responsive law

WCAG 2.2 AA is release-blocking. Require keyboard operation, visible focus,
adequate contrast against the actual rendered background, accessible names
for icon-only controls, semantic landmarks/controls, reduced-motion support
and usable touch targets.

Every product surface must work on desktop, tablet and mobile while preserving
task hierarchy.

## 7. Motion and anti-slop law

Motion communicates state, continuity or hierarchy only. Use the canonical
100–300ms timing/easing tokens and respect `prefers-reduced-motion`.
No bounce, gratuitous spring, decorative particles, meaningless glows,
purple AI washes or visual novelty without semantic purpose.

Never ship generic KPI-card grids without hierarchy, giant numbers without a
decision, excessive glassmorphism, inconsistent spacing/buttons, or empty AI
marketing filler.

## 8. Canonical components

One component, one canonical implementation. Existing canonical components
must be extended rather than duplicated. A new canonical component must be
registered in the constitution in the same change.

No one-off button, input, modal, empty state, toast, metric representation,
AI surface, page header or navigation treatment may be introduced without an
explicit, reviewed constitutional exception.

## 9. Benchmark principles

Avenize may learn from Raylight's precision and spatial craft, ChatGPT's
task-oriented simplicity, Notion's reusable-system consistency, and Apple's
clarity, hierarchy, feedback and accessibility. Avenize must not copy their
visual identity, proprietary assets or interfaces.

## 10. Enforcement

`scripts/check_design_constitution.py` is a **zero-violation** gate. A
historical baseline can record debt for audit, but it cannot excuse current
violations. The current tree must be clean.

The gate checks forbidden hard-coded colors, legacy color utilities,
arbitrary layout tokens, prohibited browser dialogs, anti-slop patterns and
the canonical Avenize logo contract.

CI must execute this gate for pull requests and protected production branches;
failure blocks the build/release path.

## 11. Exceptions

No silent exceptions. Any exception must be narrow, justified, reviewed and
recorded. Accessibility, security, brand integrity and production usability
cannot be waived as cosmetic preferences.

## 12. Release law

**100% constitutional compliance is required before release.**

A successful build, a historical baseline pass, or a local-only result is not
proof of production readiness. The operational truth remains:

**CODE ≠ LOCAL ≠ LIVE ≠ REAL JOURNEY.**
