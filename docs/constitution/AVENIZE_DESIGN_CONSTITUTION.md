# AVENIZE DESIGN CONSTITUTION

**Status:** Governing design law. **Version:** 3.0 (2026-09-17)

The brand identity is governed by `AVENIZE-BRAND-CONSTITUTION.md`. This document governs its product implementation. If an implementation conflicts with the brand constitution, the brand constitution wins.

---

## D1 — Human-first brand expression

1. Avenize's master brand line is **The Home of Human Progress**.
2. The master tagline is **Make More Possible**; the product message is **See more. Understand more. Achieve more.**
3. The approved wordmark direction is Direction C — Fully Connected (Progressive Motion): lowercase connected `avenize` wordmark only. No separate A-symbol or unrelated icon.
4. The experience should feel simple, human, innovative, inclusive, trustworthy, optimistic and practical.
5. AI is capability, not visual identity. Avoid AI-themed visual language, terminology and effects.
6. The desired user feeling is: **I understand what is happening, and I know what to do next.**

## D2 — Green-led visual system (HARD RULE)

1. Deep Forest `#073A2B` is the primary brand anchor.
2. Growth Green `#0B6042` is the action/interactive green.
3. Progress Lime `#C5FF91` is a selective progress accent, not a default text background.
4. Soft Green `#E5F2E8` is a supporting surface.
5. White `#FFFFFF`, Warm Neutral `#F5F5F2` and Charcoal `#202A25` complete the foundation.
6. All runtime colour use must resolve through shared semantic `--av-*` tokens. No parallel palette or hardcoded product identity colours.
7. Semantic colours communicate success, attention, error and information; they must remain distinct from decorative brand colours and meet WCAG contrast requirements.
8. Retired navy/gold, plum/coral/gold, neutral-only and blue/violet gradient identity layers must not remain active in the canonical runtime stack.
9. Radius uses the 8 / 12 / 16 / 24px scale. Spacing uses the 4px grid.

## D3 — Typography (HARD RULE)

1. **Manrope Variable** is the primary Avenize typeface for headings, body text, navigation, controls, marketing and product interfaces.
2. **IBM Plex Mono** is the supporting typeface for figures, identifiers, codes, timestamps and specialist data only.
3. Both families must be self-hosted in production with robust system fallbacks.
4. Do not load Hanken Grotesk, Google Sans or Geist as Avenize brand typefaces.
5. Typography must remain readable, responsive and accessible. Avoid excessive all-caps, compressed display styling and decorative font mixing.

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

Existing canonical systems include Shell, Modal/Dialog, EmptyState, Skeleton, ErrorBoundary/Toast, RepresentationEngine, BusinessHomeCards, Evidence/ClaimTag, ApprovalRouter/Reversal, MeetingComponents/VideoRoom, CommandPalette, AskAveni## D14 — Brand constitution enforcement

`scripts/check_brand_constitution.py` is a mandatory CI gate alongside `scripts/check_design_constitution.py`.

The gate must verify:
- the master line **The Home of Human Progress** and tagline **Make More Possible** appear in canonical public metadata;
- the product message **See more. Understand more. Achieve more.** is used consistently where the brand message is presented;
- Manrope Variable and IBM Plex Mono are the only approved brand font families and are self-hosted;
- the canonical runtime token source implements Deep Forest, Growth Green, Progress Lime, Soft Green, White, Warm Neutral and Charcoal;
- retired palette/font layers do not override the canonical token source;
- the lowercase connected wordmark is used without an unrelated symbol;
- Cloudflare remains the production serving path and Vercel Git deployments remain disabled.

 and remains usable on mobile, tablet and desktop. Desktop complexity must not simply be squeezed into a smaller viewport.

## D13 — Token-only styling (HARD RULE, CI-ENFORCED)

Every runtime colour must resolve through `--av-*` tokens. Hardcoded colours in product UI are design drift.

The existing drift gate remains active, but enforcement now also verifies the brand typeface and core brand identity.

## D14 — Brand constitution enforcement

`scripts/check_brand_constitution.py` is a mandatory CI gate alongside `scripts/check_design_constitution.py`.

The gate verifies:

- the canonical font is Hanken Grotesk Variable;
- Google Sans is not used in runtime brand styles;
- the canonical line **The Avenue for Business** is present in public metadata;
- core identity styles remain neutral-first;
- prohibited purple/violet AI treatments are not reintroduced into the core brand layer;
- the Cloudflare-controlled release path keeps Vercel Git deployments disabled.

## D15 — Final acceptance test

A new screen must answer yes to all of the following:

1. Does it express **The Home of Human Progress** and **Make More Possible**?
2. Does it feel human rather than AI-styled?
3. Is its purpose immediately clear?
4. Are business objects and relationships understandable?
5. Is the next action obvious?
6. Are all four journey states handled?
7. Is motion purposeful?
8. Does it use canonical components and tokens?
9. Does it work across breakpoints?
10. Is it accessible?
