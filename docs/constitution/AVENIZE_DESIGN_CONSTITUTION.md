# AVENIZE DESIGN CONSTITUTION

**Status:** Governing product design law. **Version:** 3.1 (2026-12-28)

The brand identity is governed by `AVENIZE-BRAND-CONSTITUTION.md` (v4.0). This document governs product visual implementation; `AVENIZE-DESIGN-CONSTITUTION.md` governs UX/UI and interaction quality; `docs/constitution/AVENIZE_VISUAL_SYSTEM_V1.md` operationalizes the visual system; AEEC governs evidence and cross-surface engineering certification. These standards are layered, not substitutes. Brand rules govern brand expression; UX/UI rules govern interaction and usability; this document governs product visual design; the Visual System defines implementation patterns.

---

## D1 — Human-first brand expression

1. Avenize's public promise is **Your business, in clear view.** The Home of Human Progress is an internal ambition only, not public-facing copy.
2. The product should feel human, clear, calm, capable, thoughtful, confident, warm and precise.
3. AI is capability, not visual identity. Avoid AI-themed visual language, terminology and effects.
4. The desired user feeling is: **I understand my business.**

## D2 — Forest-led visual system (HARD RULE)

1. Core identity uses forest `#12372A`, parchment `#F5F1E6`, obsidian `#101614`, slate `#55615C`, emerald `#0F7A55`, and solar gold `#D9A21B` through semantic `--av-*` tokens.
2. Semantic colours are reserved for meaningful state: success, attention, error and information.
3. Purple/violet is not the Avenize brand identity or AI treatment.
4. Cards use subtle elevation; borders are reserved for controls, tables and dividers.
5. Radius uses the 8 / 12 / 16 / 24px scale.
6. Spacing uses the 4px grid.

## D3 — Typography (HARD RULE)

1. **Newsreader** is the editorial display family; **Plus Jakarta Sans** is the product/UI family; **JetBrains Mono** is the operational-data family.
2. Self-hosted, pinned font assets and system fallbacks are required for resilience.
3. Do not interchange the three type roles; do not introduce Hanken Grotesk, Manrope, Geist or another parallel primary family.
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
- JavaScript animation engines (including GSAP) must read durations from the canonical `--av-motion-*` tokens and easing from `--av-ease-standard`; literal per-component timing/easing values are prohibited.
- Scroll smoothing is a separate behaviour governed by `--av-motion-scroll`, not an undocumented transition duration.
- Runtime motion controllers must subscribe to changes in `prefers-reduced-motion`, stop active motion when reduction is enabled, and restore normal behaviour only when the preference is disabled again.

No bounce, flashing, ornamental particle systems or decorative motion.

`prefers-reduced-motion` is mandatory in both CSS and JavaScript.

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

The structural component and route styles live in `src/styles/avenize-design-constitution.css`. Canonical brand tokens live in `src/styles/avenize-constitution.css`, imported last by `src/styles/avenize.css`. The structural stylesheet supplies geometry and component states; it does not own a competing palette or typography system.

The existing drift gate remains active. The brand gate verifies all three approved type roles, self-hosted pinned assets, public identity, semantic palette mappings, and the public marketing surface.

## D14 — Brand constitution enforcement

`scripts/check_brand_constitution.py` is a mandatory CI gate alongside `scripts/check_design_constitution.py`.

The gate verifies:

- the canonical type roles are Newsreader, Plus Jakarta Sans and JetBrains Mono, with no parallel primary type families;
- Google Sans is not used in runtime brand styles;
- the public tagline **Your business, in clear view.** is present in public metadata;
- core identity styles remain forest-led with parchment surfaces and token-only colour;
- prohibited purple/violet AI treatments, decorative gradients and glass/blur treatments are not reintroduced into the public brand layer;
- the public wordmark is lowercase `avenize` and text-only in the primary header;
- the internal ambition is never emitted as public-facing copy;
- the canonical token layer is loaded after legacy runtime styles.


## D15 — Final acceptance test

A new screen must answer yes to all of the following:

1. Does it express **Your business, in clear view** through the approved Avenize identity?
2. Does it feel human rather than AI-styled?
3. Is its purpose immediately clear?
4. Are business objects and relationships understandable?
5. Is the next action obvious?
6. Are all four journey states handled?
7. Is motion purposeful?
8. Does it use canonical components and tokens?
9. Does it work across breakpoints?
10. Is it accessible?
