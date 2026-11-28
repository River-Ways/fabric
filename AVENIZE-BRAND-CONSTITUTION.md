# AVENIZE BRAND CONSTITUTION

**Status:** Governing brand law
**Version:** 3.1
**Effective:** 2026-11-28

This document is the single source of truth for the Avenize brand identity. It governs the public website, product application, onboarding, Sarah, native surfaces, documents, campaigns, social creative, and brand assets.

## 1. Brand definition

### Brand name
**Avenize**

### Brand meaning
Avenize is derived from **avenue**: a clear route, a place where things connect, and a way forward.

### Brand line
**The Avenue for Business.**

### Brand essence
**Clarity in motion.**

### Brand promise
**A clearer way to run your business.**

### Product category
**Business Operating System** is the descriptive category. It is not the primary brand idea.

## 2. Core idea

Businesses contain many moving parts: people, customers, sales, quotes, orders, money, work, and decisions.

Avenize brings those parts together and gives the business a clearer way through them.

The brand idea is:

**See → Understand → Decide → Act → Move Forward**

The avenue metaphor should be felt through connection, direction, continuity, and progress rather than illustrated literally with road graphics.

## 3. Brand personality

Avenize is:

- Human
- Clear
- Calm
- Capable
- Thoughtful
- Confident
- Warm
- Precise
- Progressive

Avenize is never:

- Robotic
- Noisy
- Corporate for its own sake
- Aggressive
- Futuristic for decoration
- Overly playful
- Technical when plain language works
- Salesy
- AI-theatrical

## 4. Human-over-AI principle

Avenize uses advanced intelligence underneath the experience, but the interface must not look like an AI product.

Do not make AI terminology, glowing effects, purple gradients, chat boxes, robots, or synthetic imagery the visual identity.

AI is infrastructure and capability. Human understanding is the experience.

The desired user feeling is:

> **I understand my business.**

not:

> I am using an AI application.

## 5. Logo

The logo represents:

- Connection
- Direction
- Flow
- Continuity
- Movement
- A way forward

The symbol does not need to literally depict an avenue or the letter A. Its recognition comes from consistent use.

### Logo behaviour

Static usage is simple and confident: primarily Avenize Black on light surfaces or white on dark surfaces.

In motion, the mark may express separation → connection → direction, but logo animation must remain restrained and purposeful.

## 6. Colour

### Primary identity

**Obsidian** — `#111410` (primary brand anchor)
**Graphite** — `#242820` (deep supporting surface)
**Electric Lime** — `#D8F45B` (signature accent)
**Porcelain** — `#F5F5F0` (warm neutral surface)
**Sage** — `#74796F` (muted supporting tone)

The identity is Obsidian + Electric Lime, supported by warm editorial neutrals. Electric Lime is an accent, not a default body-text color: use Obsidian text on lime surfaces and reserve lime-on-dark for clear, high-contrast emphasis.

### Semantic colour

Colour may communicate meaning:

- Green — healthy, complete, successful
- Amber — attention, pending, caution
- Red — problem, risk, failure
- Blue — information or contextual communication

Semantic colours are not decorative workspace branding.

### Prohibited identity treatment

Avenize must not use a blue-to-violet or purple gradient as its signature brand treatment.

Purple must not be used as an AI identity colour.

Dark surfaces use Obsidian/Graphite with Porcelain text; light surfaces use Porcelain/white with Obsidian text. Electric Lime must not be used for small text on light backgrounds. Workspace theme customization may adjust customer-specific accents without replacing the Avenize master identity.

## 7. Typography

### Primary typeface

**Hanken Grotesk Variable**

Hanken Grotesk Variable is the single Avenize brand typeface for marketing, product UI, onboarding, Sarah, documentation, and campaign creative.

System fallbacks are allowed for resilience, but no secondary display family is part of the Avenize identity.

### Weights

- 400 — body and normal communication
- 500 — controls, labels, emphasis
- 600 — headings
- 700 — rare high-priority metrics or display emphasis

Typography should breathe. Large headlines use generous line height and controlled tracking rather than extreme display treatment.

## 8. Photography

Photography should show real people and real business contexts.

Preferred:

- Founders
- Operators
- Teams
- Customers
- Work in progress
- Natural expressions
- Natural light
- Real working environments

Avoid:

- Handshake stock photography
- Artificially perfect smiles
- Staged corporate boardrooms
- Blue-suited executive clichés
- Obvious AI-generated people

## 9. Visual language

The identity is:

**Swiss-editorial · Obsidian · Electric Lime · Spacious · Human · Object-based · Precise**

Cards are information objects, not decoration.

Business objects include people, customers, leads, requests, quotes, orders, payments, tasks, meetings, projects, and documents.

Each important object should make its identity, status, relationship, context, and next action understandable.

## 10. Motion identity

Motion represents:

- Arrival
- Connection
- Direction
- Progress
- Continuity
- Completion
- Change

Product motion is subtle and responsive.

Marketing motion may be more expressive but must remain coherent with the same identity.

No motion exists only to demonstrate technical capability.

Respect `prefers-reduced-motion` everywhere.

## 11. Voice

Avenize speaks plainly and confidently.

Prefer:

**Know what changed.**

**See what's happening.**

**What needs your attention?**

**Let work move forward.**

Avoid:

**AI-powered business intelligence platform**

**Seamless transformation**

**Unleash your potential**

**The future of AI-powered business**

The product should explain outcomes and actions before technology.

## 12. Product relationship model

Avenize should make business relationships visible.

Example:

**Customer**
→ **Quote**
→ **Order**
→ **Payment**
→ **Revenue**

This is how the Avenue idea becomes product behaviour: things connect, move, and become understandable.

## 13. Marketing relationship model

The marketing website follows the same narrative:

**Complexity → Connection → Understanding → Direction → Progress**

The website should demonstrate the product instead of merely describing it.

Real people, real business situations, and real product interfaces are preferred over abstract AI spectacle.

## 14. Non-negotiable rules

1. **Avenize means The Avenue for Business.**
2. **Hanken Grotesk Variable is the single brand typeface.**
3. **Obsidian is the primary brand anchor; Electric Lime is the controlled signature accent.**
4. **AI is not the visual identity.**
5. **Real people are preferred over synthetic people.**
6. **Motion communicates direction or state.**
7. **Plain language beats technical language.**
8. **The app and marketing site share one identity.**
9. **New design work extends existing Avenize tokens and components.**
10. **Any deliberate exception must be documented and reviewed.**

## 15. Enforcement

Brand enforcement is part of the release gate.

The repository must verify:

- Hanken Grotesk Variable is the canonical typeface in runtime styles.
- Google Sans is not used as an Avenize runtime typeface.
- The canonical brand line is present in the public metadata.
- Runtime brand tokens resolve to Obsidian `#111410` and Electric Lime `#D8F45B`, with semantic status colors kept separate.
- New AI-slop identity patterns do not enter the application.

The brand constitution is normative. The implementation may evolve; the identity principles do not drift accidentally.
