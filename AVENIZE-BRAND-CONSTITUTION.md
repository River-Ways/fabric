# AVENIZE BRAND CONSTITUTION

**Status:** Governing brand law  
**Version:** 4.0  
**Effective:** 2026-12-25

This document is the single source of truth for the Avenize identity across the public website, product application, onboarding, Sarah, native surfaces, documents, campaigns and brand assets. It supersedes earlier brand systems, including the navy/blue identity, neutral-first black-and-white system, geometric mark and Hanken-only typography rules.

## 1. Brand definition

**Brand name:** Avenize  
**Product category:** Global, AI-native Business Operating System  
**Brand promise:** A clearer way to run your business.  
**Brand essence:** Connected progress.

Avenize brings people, customers, money, work and decisions into one connected operating experience. It should help a business owner understand the state of the business quickly, see what matters, and move the next piece of work forward.

There is no mandatory external slogan. Do not use the retired phrase “The Avenue for Business”.

## 2. Brand personality

Avenize is human, clear, calm, capable, warm, intelligent, precise and alive through useful motion and feedback—not visual noise. The intended feeling is: “This is my app for me and my business.”

## 3. Core identity system

### Colour

The active palette is forest-green-led, with warm parchment surfaces and restrained semantic accents.

| Role | Token | Value |
|---|---|---|
| Primary forest | `--av-primary` | `#15382c` |
| Forest hover | `--av-primary-hover` | `#1e4d3d` |
| Obsidian | `--av-text` | `#111615` |
| Slate ink | `--av-text-secondary` | `#3d4845` |
| Muted slate | `--av-text-muted` | `#6e7a76` |
| Warm parchment | `--av-home-bg` | `#f6f3ec` |
| Ivory surface | `--av-surface` | `#fcfbf8` |
| Emerald positive | `--av-success` | `#1b7f5c` |
| Solar gold | `--av-accent` | `#c9972c` |

Forest owns primary actions and active navigation. Obsidian and slate own hierarchy. Parchment and ivory own light surfaces. Emerald communicates positive states. Solar gold is a restrained precision accent. Warning, danger and informational states remain semantically distinct. Blue, cyan and violet are not Avenize brand colours.

### Typography

- **Display and wordmark:** Fraunces, with Newsreader and Georgia fallbacks.
- **Product interface:** Plus Jakarta Sans, with Inter and system UI fallbacks.
- **Numbers and technical metadata:** JetBrains Mono, with system monospace fallbacks.

Use sentence case, clear hierarchy, restrained tracking and tabular figures for aligned numeric data.

**Implementation status:** These families are currently declared as CSS stacks. Their self-hosted font assets and package-lock dependencies have not yet been installed and verified. Do not claim that the exact typefaces are being rendered in production until font files are bundled and browser tests prove them.

### Wordmark

The only Avenize identity lockup is the lowercase text wordmark: **avenize**.

No geometric symbol, icon, monogram, stacked planes, mascot or decorative mark accompanies it. Use forest on light surfaces and currentColor for monochrome/inverse contexts. Preserve the lowercase spelling.

The `AvenizeMark` component name is retained temporarily for compatibility with existing call sites, but it renders the text-only wordmark.

## 4. Product expression

The same identity governs every product module. Modules may adapt density and task composition, but they may not invent a separate brand. Sarah is a calm resident chief of staff, not a detached purple chatbot. AI recommendations must be grounded in accessible business data, show provenance where useful, respect permissions, and leave consequential actions under owner control. Never fabricate customer records, metrics, integrations, signatures, sync states or business outcomes.

## 5. Interaction and motion

- Micro-interactions: approximately 120–180ms.
- Drawers and overlays: approximately 200–280ms.
- Use purposeful easing and avoid layout shift.
- Handle loading, success, error, empty, partial, offline and permission states.
- Optimistic changes require rollback or undo when the server rejects them.
- Respect `prefers-reduced-motion`.
- Show `⌘K` on Apple platforms and `Ctrl+K` on Windows/Linux.

## 6. Surface and craft rules

- Use a 4px spacing rhythm.
- Use subtle hairline borders and soft, layered shadows.
- Default cards to 12px radius; controls to 8–10px; reserve larger radii for sheets and prominent panels.
- Keep icon stroke and optical sizing consistent; icons support labels rather than replacing them.
- Use tabular numerals for financial, operational and statistical values.
- Truncate long user content gracefully and expose the full value through an accessible tooltip or title.
- Desktop may use a three-zone shell; tablet and mobile must adapt rather than compressing the desktop layout.

## 7. Prohibited legacy identity

The following are retired and must not be reintroduced as active policy: “The Avenue for Business” as the brand line; Hanken Grotesk as the canonical typeface; navy/royal blue and electric blue/cyan brand palettes; neutral-first black/white as the defining brand identity; geometric stacked-plane Avenize symbol or icon-first lockup; violet/purple AI identity treatments.

Historical documents may retain these references only when clearly marked as superseded history. Active code, tests, release gates, assets and governing guidance must follow this constitution.

## 8. Acceptance

A brand change is not complete because a token file changed. It must be checked across auth, shell, public marketing, onboarding, dashboard, module surfaces, PWA metadata and native app assets. Verify actual rendered output at mobile, tablet and desktop sizes, test accessibility and reduced motion, and certify the exact commit SHA before release.
