# AVENIZE DESIGN CONSTITUTION

**Status:** Governing design law
**Version:** 3.0
**Effective:** 2026-09-17

This document governs visual and experiential implementation across the Avenize product. Brand identity is governed by `AVENIZE-BRAND-CONSTITUTION.md`; product design must express that identity.

## A1 — Brand expression

Avenize is **The Avenue for Business**: a clear, connected way through the complexity of running a business.

The product must feel:

**human · clear · calm · capable · thoughtful · confident · warm · precise**

The app is not an AI-themed interface. AI may power capabilities, but the visible experience must remain human and understandable.

## A2 — Visual foundation

1. **Neutral-first:** primary surfaces use Avenize Black `#111111`, White `#FFFFFF`, Mist `#F5F5F5`, Stone `#E7E7E7`, and Slate `#71717A` through `--av-*` tokens.
2. **Semantic colour only:** green, amber, red, and blue communicate meaningful state. They are not decorative workspace branding.
3. **Typography:** Geist is the single Avenize typeface. System fallbacks are permitted for resilience; a second display family is not.
4. **Spacing:** 4px grid. Use the existing Avenize spacing tokens; avoid arbitrary layout values.
5. **Radius:** 8 / 12 / 16 / 24px scale. Do not stack rounded containers unnecessarily.
6. **Elevation:** subtle shadows for information surfaces. Hairline borders remain for controls, tables, and dividers when needed.
7. **Icons:** Lucide, consistent stroke and size scale; icons must communicate meaning or wayfinding.

## A3 — Object-first interface

The basic product unit is the **business object**, not a generic dashboard widget.

Examples: Person, Customer, Lead, Request, Quote, Order, Payment, Revenue, Task, Meeting, Project, Document.

Important objects should make five things clear when relevant:

**identity → status → relationship → context → next action**

Cards are containers for these objects. They are not decorative tiles.

## A4 — Business avenue / relationship principle

Avenize should expose how business objects connect and move.

Example:

**Lead → Request → Quote → Accepted → Order → Revenue**

The interface should help the user answer:

- Where is this now?
- Where did it come from?
- Where is it going?
- What happens next?

Relationships are visualised with clear sequencing and continuity rather than technical diagrams.

## A5 — Human language

Use plain language before technical language.

Prefer:

- **Know what changed.**
- **See what's happening.**
- **What needs your attention?**
- **Let work move forward.**
- **Ask Avenize.**

Avoid generic AI-SaaS language such as:

- AI-powered
- Seamless
- Game-changing
- Elevate
- Unleash
- AI magic
- Autonomous intelligence

The interface describes what happened and what the user can do next.

## A6 — Home experience

The home surface is an orientation space, not a uniform KPI grid.

Preferred sequence:

**orientation → attention → understanding → action**

Example:

> Good morning.
>
> Here's what needs your attention.

Then show a small number of meaningful business signals and relationships.

Role personalisation may change emphasis, but not the underlying visual language or authorization model.

## A7 — Intelligence presentation

Intelligence must be understandable without announcing AI.

Use the causal sequence:

**DATA → SIGNAL → INSIGHT → WHY → RISK / OPPORTUNITY → RECOMMENDATION → ACTION → OUTCOME**

Every meaningful metric should have enough context to support a decision.

Avoid walls of giant numbers, isolated analytics, or decorative “intelligence” panels.

## A8 — Sarah

Sarah is part of Avenize, not a separate application.

Sarah uses the same typography, tokens, cards, controls, motion, focus states, accessibility rules, and brand language as the rest of the product.

Sarah should sound like a thoughtful colleague:

> I noticed something you may want to look at.

not:

> AI anomaly detected.

## A9 — Four-state experience contract

Every asynchronous user journey must distinguish:

### Loading

Use the most informative appropriate loader:

- skeleton screens for content loading;
- small spinners only for immediate control actions;
- progress bars for measurable multi-step processes;
- progressive construction for complex generated views.

### Success

Confirm the action and reveal the resulting object or next step. Success should be obvious without being theatrical.

### Error

Explain what happened, give useful context, and provide a clear recovery action.

### Empty

Explain why the space is empty and show the useful first action. Empty, loading, and error are never interchangeable.

## A10 — Motion

Motion exists to explain **direction, continuity, state, or progress**.

Product motion defaults:

- 100ms — immediate feedback
- 200ms — normal interaction
- 280ms — structural transition
- 360ms — emphasis

Default easing: `cubic-bezier(0.2, 0, 0, 1)`.

No bounce, spring, flashing, ornamental particle systems, or motion without semantic purpose.

Respect `prefers-reduced-motion`.

### Motion roles

**Motion / CSS:** product interaction and state transitions.

**GSAP:** marketing storytelling, scroll choreography, product demonstrations, and brand motion.

**Anime.js:** specialised lightweight sequences only where materially useful.

These tools are implementation tools, not competing visual languages.

## A11 — Marketing and product continuity

`avenize.com` and `app.avenize.com` share:

- typography
- colour foundation
- photography direction
- card/object language
- voice
- motion principles
- logo behaviour

The marketing site may be more expressive, but it must still look like the product it introduces.

## A12 — Photography and imagery

Prefer real people, real businesses, and natural working environments.

Avoid obvious AI-generated people, staged executive clichés, handshake stock photography, and decorative abstract AI imagery.

Generated assets may support production, but the final brand should feel human.

## A13 — Anti-AI-slop rules

Never ship as Avenize identity:

1. Purple or violet AI gradients.
2. Decorative glowing blobs or orbs without meaning.
3. Excessive glassmorphism.
4. Generic three-card SaaS feature grids as the primary storytelling device.
5. Card-within-card-within-card nesting.
6. Futuristic holographic UI.
7. Robot / AI mascot visual language.
8. Excessive icon decoration.
9. Decorative animation without semantic purpose.
10. Giant metrics without a decision or context.
11. Generic AI copy clichés.
12. Multiple competing primary button treatments.

## A14 — Canonical components

Extend canonical components before creating new visual primitives.

The existing shared systems remain the implementation base for:

- Shell / navigation
- Button / input / dialog
- EmptyState
- Skeleton
- ErrorBoundary / Toast
- RepresentationEngine
- BusinessHomeCards
- Evidence / ClaimTag
- ApprovalRouter / Reversal
- MeetingComponents / VideoRoom
- CommandPalette
- AskAvenize / AICapture

A new canonical component requires a documented reason and an update to the component inventory.

## A15 — Accessibility

WCAG 2.2 AA is the baseline.

Required:

- 4.5:1 minimum small-text contrast;
- visible keyboard focus;
- accessible icon-only controls;
- labelled form controls;
- keyboard navigability;
- one main landmark per page;
- reduced-motion support.

Accessibility failures in auth, onboarding, checkout, meetings, or other critical workflows are release blockers.

## A16 — Responsive behaviour

Mobile-first is mandatory.

Every surface must remain usable on mobile, tablet, and desktop without simply collapsing desktop complexity into a smaller viewport.

## A17 — Token enforcement

Every runtime colour must resolve through `--av-*` tokens. Hardcoded colours in product UI are design drift.

The design system is intentionally centralised so a brand correction can be applied without creating page-specific themes.

## A18 — Brand enforcement gate

`AVENIZE-BRAND-CONSTITUTION.md` is enforced alongside this design constitution.

The CI gate verifies:

- Geist is the canonical runtime typeface;
- Google Sans is absent from runtime brand styles;
- the canonical brand line is present in public metadata;
- prohibited AI identity treatments are absent from core brand styles;
- Vercel Git deployments remain disabled on the Cloudflare-controlled release path.

## A19 — Final quality test

A new screen is acceptable only when all answers are yes:

1. Does it feel like **The Avenue for Business**?
2. Does it feel human rather than AI-styled?
3. Is the primary purpose immediately clear?
4. Are business objects and relationships understandable?
5. Is the primary action obvious?
6. Is motion purposeful?
7. Are loading / success / error / empty states handled?
8. Does it use canonical components and tokens?
9. Does it work across mobile / tablet / desktop?
10. Is it accessible?

**The goal is not to add visual sophistication. The goal is to make business complexity feel simple.**
