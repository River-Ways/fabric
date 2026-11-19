# AVENIZE DESIGN CONSTITUTION

**Status:** Governing design law. **Version:** 5.0 (2026-11-19)

The brand identity is governed by `AVENIZE-BRAND-CONSTITUTION.md`. This document governs its product implementation. If an implementation conflicts with the brand constitution, the brand constitution wins.

---

## D1 — Human-first brand expression

1. Avenize is **Business, in sync.**.
2. The product should feel human, clear, calm, capable, thoughtful, confident, warm and precise.
3. AI is capability, not visual identity. Avoid AI-themed visual language, terminology and effects.
4. The desired user feeling is: **I understand my business.**

## D2 — Obsidian + Electric Lime visual system (HARD RULE)

1. **Obsidian `#08070C`** is the primary structural colour; **Electric Lime `#C9FA00`** is the signature accent; **Soft White `#F5F5F0`** is the supporting identity and light-surface neutral.
2. White `#FFFFFF`, Stone `#E7EBE2`, and Slate `#68716C` establish the extended neutral surface and text hierarchy through `--av-*` tokens.
3. The system remains neutral-first: Obsidian and quiet neutral surfaces carry the interface; Electric Lime is reserved for purposeful emphasis, selected states, and meaningful interaction. Never use lime as a blanket background or decoration.
4. Semantic colours are reserved for meaningful state: success, attention, error and information.
5. Purple/violet is not the Avenize brand identity or AI treatment.
6. Cards use subtle elevation; borders are reserved for controls, tables and dividers.
7. Radius uses the 8 / 12 / 16 / 24px scale.
8. Spacing uses the 4px grid.

## D3 — Typography (HARD RULE)

1. **Hanken Grotesk Variable is the single Avenize typeface.**
2. System fallbacks are permitted for resilience.
3. A second display family is not part of the Avenize identity.
4. Google Sans is not an Avenize runtime font.
5. Weight guidance: 400 body, 500 controls/emphasis, 600 headings, 700 only for rare high-priority display metrics.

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

- the canonical font is Hanken Grotesk Variable;
- Google Sans is not used in runtime brand styles;
- the canonical line **Business, in sync.** is present in public metadata;
- Obsidian and Electric Lime are enforced through canonical runtime tokens with neutral-first restraint;
- prohibited purple/violet AI treatments are not reintroduced into the core brand layer;
- the Cloudflare-controlled release path keeps Vercel Git deployments disabled.
- canonical light/dark text and action pairings meet WCAG AA contrast of at least 4.5:1;
- tenant-selected brand colours cannot override Avenize product chrome;
- app and marketing surfaces retain visible keyboard focus, reduced-motion support and a keyboard-operable skip link.

The source-level accessibility and identity-boundary checks run through `scripts/check_brand_accessibility.py` and its unit tests in the Brand Constitution workflow. Browser-based accessibility and responsive visual QA remain required release evidence.

## D15 — Final acceptance test

A new screen must answer yes to all of the following:

1. Does it feel like **Business, in sync.**?
2. Does it feel human rather than AI-styled?
3. Is its purpose immediately clear?
4. Are business objects and relationships understandable?
5. Is the next action obvious?
6. Are all four journey states handled?
7. Is motion purposeful?
8. Does it use canonical components and tokens?
9. Does it work across breakpoints?
10. Is it accessible?
