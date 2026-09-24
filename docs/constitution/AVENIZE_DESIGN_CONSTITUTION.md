# AVENIZE DESIGN CONSTITUTION

**Status:** Governing design law. **Version:** 3.0 (2026-09-17)

**Canonical source for UX/UI:** `AVENIZE-DESIGN-CONSTITUTION.md` (repo root,
v4.0) is the canonical **UX/UI** constitution and explicitly supersedes the
product-UX portions of this document. This file remains authoritative for the
brand-expression and visual-language rules it states; where the two differ on
UX/UI behaviour, the v4.0 root document wins. Do not add a third competing
statement of design law — extend one of these two.

The brand identity is governed by `AVENIZE-BRAND-CONSTITUTION.md`. This document governs its product implementation. If an implementation conflicts with the brand constitution, the brand constitution wins.

---

## D1 — Human-first brand expression

1. Avenize is **The Avenue for Business**.
2. The product should feel human, clear, calm, capable, thoughtful, confident, warm and precise.
3. AI is capability, not visual identity. Avoid AI-themed visual language, terminology and effects.
4. The desired user feeling is: **I understand my business.**

## D2 — Neutral-first visual system (HARD RULE)

1. Core identity uses Avenize Black `#111111`, White `#FFFFFF`, Mist `#F5F5F5`, Stone `#E7E7E7`, and Slate `#71717A` through `--av-*` tokens.
2. Semantic colours are reserved for meaningful state: success, attention, error and information.
3. Purple/violet is not the Avenize brand identity or AI treatment.
4. Cards use subtle elevation; borders are reserved for controls, tables and dividers.
5. Radius uses the 8 / 12 / 16 / 24px scale.
6. Spacing uses the 4px grid.

## D3 — Typography (HARD RULE)

1. **Geist is the single Avenize typeface.**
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

<!-- canonical-components:start (parsed by scripts/check_ui_constitution.py) -->
Shell, Modal, Dialog, EmptyState, ErrorState, Skeleton, ErrorBoundary, Toast,
RepresentationEngine, BusinessHomeCards, Evidence, ClaimTag, MeetingComponents,
MeetingChatPanel, CommandPalette, AskAvenize, AICapture
<!-- canonical-components:end -->

`ApprovalRouter`/`Reversal` and `VideoRoom` were previously listed here but no
such modules have ever existed in the repository (not tracked on `main`, no
add-commit in history). They were removed rather than left as phantom
primitives that invite a second implementation. Approval routing is currently
performed inline by the Approvals surface; a shared primitive remains an open
opportunity, not an existing canonical component.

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

- the canonical font is Geist;
- Google Sans is not used in runtime brand styles;
- the canonical line **The Avenue for Business** is present in public metadata;
- core identity styles remain neutral-first;
- prohibited purple/violet AI treatments are not reintroduced into the core brand layer;
- the Cloudflare-controlled release path keeps Vercel Git deployments disabled.

## D15 — Final acceptance test

A new screen must answer yes to all of the following:

1. Does it feel like **The Avenue for Business**?
2. Does it feel human rather than AI-styled?
3. Is its purpose immediately clear?
4. Are business objects and relationships understandable?
5. Is the next action obvious?
6. Are all four journey states handled?
7. Is motion purposeful?
8. Does it use canonical components and tokens?
9. Does it work across breakpoints?
10. Is it accessible?
