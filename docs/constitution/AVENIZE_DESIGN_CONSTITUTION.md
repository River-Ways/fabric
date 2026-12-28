# AVENIZE DESIGN CONSTITUTION

**Status:** Governing design law. **Version:** 4.0 (2026-12-28)

The brand identity is governed by `AVENIZE-BRAND-CONSTITUTION.md`. This document governs its product implementation. If an implementation conflicts with the brand constitution, the brand constitution wins.

---

## D1 — Human-first brand expression

1. Avenize's public brand line is **Your business, in clear view.**
2. The product should feel human, clear, calm, capable, thoughtful, confident, warm and precise.
3. AI is capability, not visual identity. Avoid AI-themed visual language, terminology and effects.
4. The desired user feeling is: **I understand my business.**

## D2 — Forest-and-parchment visual system (HARD RULE)

1. Core identity uses Forest `#12372A`, Parchment `#F5F1E6`, Obsidian `#101614`, Slate `#55615C`, Emerald `#0F7A55` and Gold `#D9A21B` through canonical `--av-*` tokens.
2. Forest is the primary brand; parchment is the signature light canvas; gold is reserved for sparse highlights.
3. Semantic colours are reserved for meaningful state: success, attention, error and information.
4. Electric lime, purple/violet AI styling and generic blue-purple signature gradients are prohibited.
5. Cards use subtle elevation; borders are reserved for controls, tables and dividers.
6. Radius uses the 8 / 12 / 16 / 24px scale. Spacing uses the 4px grid.

## D3 — Typography (HARD RULE)

1. Editorial display: Fraunces or Newsreader.
2. Interface and body: Plus Jakarta Sans or Inter.
3. Technical/data: JetBrains Mono, used sparingly.
4. Self-hosted font assets are preferred when installed; robust system fallbacks are mandatory.
5. Do not make CI depend on a font package that is not present in the lockfile.
6. Use sentence case and maintain readable hierarchy.

## D4 — Object-first design

1. The primary visual unit is the business object, not a generic dashboard widget.
2. Important objects make identity, status, relationship, context and next action understandable.
3. Business relationships should be visible through natural sequencing and continuity.
4. Example: **Lead → Request → Quote → Accepted → Order → Revenue**.

## D5 — Human language

Use plain language before technical language.

Prefer:

- Know what changed.
- See what's happening.
- What needs your attention?
- Let work move forward.
- Ask Avenize.

Avoid generic AI-SaaS phrases and technology-forward copy when an outcome can be stated plainly.

## D6 — Four-state experience contract

Every asynchronous journey distinguishes:

**Loading → Success → Error → Empty**

- Loading uses skeletons for content, small spinners only for immediate actions, progress bars for measurable multi-step work, and progressive construction for complex views.
- Success confirms the completed action and exposes the resulting object or next step.
- Error explains the problem and gives a recovery action.
- Empty explains the state and provides a useful first action.

These states must not collapse into a single generic “loading” or “no data” treatment.

## D7 — Motion

Motion communicates direction, continuity, state, progress or completion.

- 100ms immediate feedback
- 200ms normal interaction
- 280ms structural transition
- 360ms emphasis
- Default easing: `cubic-bezier(0.2, 0, 0, 1)`

No bounce, flashing, ornamental particle systems or decorative motion.

`prefers-reduced-motion` is mandatory.

## D8 — One visual language across surfaces

Marketing, pre-signup onboarding, app, Sarah, mobile and documents share the same brand foundation.

The marketing website may be more expressive, but it must still look like the product it introduces.

## D9 — Photography and generated assets

Prefer real people, real businesses and natural working environments.

Generated imagery may support production but must not make the finished product feel synthetic or AI-themed.

## D10 — Canonical component law

Reuse the canonical Avenize components before creating new visual primitives.

Existing canonical systems include Shell, Modal/Dialog, EmptyState, Skeleton, ErrorBoundary/Toast, RepresentationEngine, BusinessHomeCards, Evidence/ClaimTag, ApprovalRouter/Reversal, MeetingComponents/VideoRoom, CommandPalette, AskAvenize and AICapture.

New canonical components require a documented reason and an inventory update.

## D11 — Accessibility release gate

WCAG 2.2 AA minimum:

- 4.5:1 small-text contrast against the actual rendered background;
- visible focus states;
- accessible icon-only controls;
- associated form labels;
- keyboard navigation;
- one main landmark per page;
- reduced-motion support.

Critical accessibility defects in auth, onboarding, checkout, meetings or core business workflows block release.

## D12 — Responsive design

Every surface is designed mobile-first and remains usable on mobile, tablet and desktop. Desktop complexity must not simply be squeezed into a smaller viewport.

## D13 — Token-only styling (HARD RULE, CI-ENFORCED)

Every runtime colour must resolve through `--av-*` tokens. Hardcoded colours in product UI are design drift.

The existing drift gate remains active, but enforcement now also verifies the brand typeface and core brand identity.

## D14 — Brand constitution enforcement

`scripts/check_brand_constitution.py` is a mandatory CI gate alongside `scripts/check_design_constitution.py`.

The gate verifies:

- the public tagline **Your business, in clear view.** is present in public metadata;
- the primary wordmark remains lowercase text-first `avenize` and does not require a permanent icon;
- canonical forest, parchment, obsidian, slate, emerald and gold tokens are present;
- typography roles follow the editorial display / interface sans / technical mono system with fallbacks;
- retired slogan and retired palette expectations are not enforced;
- unrelated hosting and deployment architecture is validated by deployment gates, not the brand gate.

## D15 — Final acceptance test

A new screen must answer yes to all of the following:

1. Does it express **Your business, in clear view.**?
2. Does it feel human rather than AI-styled?
3. Is its purpose immediately clear?
4. Are business objects and relationships understandable?
5. Is the next action obvious?
6. Are all four journey states handled?
7. Is motion purposeful?
8. Does it use canonical components and tokens?
9. Does it work across breakpoints?
10. Is it accessible?
