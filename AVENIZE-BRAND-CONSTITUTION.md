# AVENIZE BRAND CONSTITUTION

**Status:** Governing brand law  
**Version:** 4.0  
**Effective:** 2026-12-25

This is the single governing identity for Avenize across the public website, product, onboarding, Sarah, mobile, documents, campaigns and brand assets. Earlier brand constitutions and guidelines are superseded by this document.

## 1. Brand

- **Name:** avenize
- **Brand line:** Connected progress.
- **Brand idea:** The Home of Human Progress.
- **Product category:** Business Operating System.
- **Promise:** A clearer, more connected way to move work and business forward.

Use the wordmark as lowercase text: **avenize**. Do not add a standalone symbol, monogram, road, arrow or decorative icon to the primary brand lockup. App-store and platform requirements may use a plain typographic treatment; they do not authorize a competing logo system.

## 2. Experience

Avenize makes complex work feel understandable and connected. The product should feel:
- human, capable and calm;
- clear without being simplistic;
- warm without being playful;
- premium without being intimidating;
- alive through purposeful motion, not decoration.

The user should feel: **“This is my app for me and my business.”**

The experience explains outcomes and next actions in everyday language. AI is an enabling capability, never the visual identity or the user's burden.

## 3. Colour system

The identity is dark-green-led, grounded by parchment and obsidian.

| Token | Value | Role |
|---|---|---|
| Forest | `#12372A` | Primary brand and action |
| Parchment | `#F5F1E6` | Main light canvas |
| Obsidian | `#101614` | Primary text and dark surfaces |
| Slate | `#55615C` | Secondary text and quiet structure |
| Emerald | `#0F7A55` | Success and healthy status |
| Solar gold | `#D9A21B` | Accent, attention and progress |

Semantic red remains reserved for errors and destructive states. Colour must never be the only carrier of meaning. Customer-defined accents may exist inside their own workspace, but cannot replace Avenize's product identity.

Retired identity systems include the navy/blue/cyan mark palette, electric-lime accents, neutral-only black/white identity, purple AI gradients and the Hanken/Geist/Google font-era brand rules. They must not be reintroduced into canonical runtime styles or governing documents.

## 4. Typography

Use these preferred family stacks:
- **Display and editorial headings:** Fraunces, then Newsreader, then Georgia/serif.
- **Product and body UI:** Plus Jakarta Sans, then Inter, then system sans-serif.
- **Technical values:** JetBrains Mono, then the system monospace stack.

Fraunces Variable, Plus Jakarta Sans Variable and JetBrains Mono Variable are bundled locally through Fontsource 6.0.0 packages under the SIL Open Font License (OFL-1.1). The app imports their variable-weight CSS at startup; fallback families remain for resilient rendering. No third-party font service is loaded at runtime.

Use clear hierarchy, readable line lengths and tabular numerals for aligned business figures. Test NGN, USD, EUR, GBP, percentages, dates, long translations and supported scripts before typography certification.

## 5. Wordmark and brand assets

The primary wordmark is lowercase text-only **avenize**. Use the canonical wordmark component/style where available. No separate icon is part of the primary identity. Do not revive the temporary layered navy/blue/cyan symbol system. Custom business logos are customer assets and must remain untouched.

## 6. Motion and interaction

Motion communicates arrival, connection, progress, state and completion. Baseline timings:
- 100ms immediate feedback;
- 200ms ordinary interaction;
- 280ms structural transition;
- 360ms emphasis.

Use the standard easing `cubic-bezier(0.2, 0, 0, 1)`. Respect `prefers-reduced-motion`. No ornamental particles, perpetual motion, gratuitous bounce or animation that delays work.

## 7. Voice and content

Write in plain, direct language. Prefer “See what changed”, “What needs attention?” and “Move work forward”. Avoid jargon, generic AI claims, false certainty and unexplained internal terminology.

## 8. Enforcement

The CI brand gate must enforce:
- the canonical forest/parchment/obsidian/emerald/gold token set;
- the preferred display, sans and mono family stacks;
- lowercase text-only wordmark direction in canonical identity documents;
- no Hanken/Geist legacy runtime font dependency;
- no old navy/blue/cyan/electric-lime palette in canonical brand layers;
- no Google Fonts or other third-party font network requests;
- the existing explicit Cloudflare production promotion boundary.

This constitution supersedes all prior brand constitutions, typography notes, mark specifications and guidelines where they conflict. Product behavior and business logic must not be changed merely to satisfy a visual rule.
