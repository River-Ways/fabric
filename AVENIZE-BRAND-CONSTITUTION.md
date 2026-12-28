# AVENIZE BRAND CONSTITUTION

**Status:** Governing brand law  
**Version:** 4.0  
**Effective:** 2026-12-28

This is the single source of truth for Avenize identity across the public website, product, onboarding, mobile applications, Sarah, documents, campaigns, social channels and brand assets. Automated checks, design protocols, implementation briefs and review templates must derive their expectations from this constitution. Retired identity language must never remain a release requirement.

## 1. Brand foundation

- **Brand name:** Avenize
- **Primary written lockup:** lowercase `avenize`, text-first.
- **Public tagline:** **Your business, in clear view.**
- **Brand promise:** See what is happening in your business and know what to do next.
- **Product category:** Business Operating System (descriptive category, not a replacement tagline).
- **Brand idea:** Clarity, connection, confidence and forward movement.

Avenize is a global business operating system for owner-led and growing businesses. It brings people, customers, money, work and decisions into a clear operating picture. It should feel approachable and useful, not like enterprise software that requires an implementer to explain it.

The former line “The Avenue for Business” is retired. It may appear in historical records solely to explain provenance; it is not approved customer-facing copy, brand metadata, a design acceptance criterion or a CI requirement.

## 2. Brand experience

Avenize should help a business owner:
1. See what is happening.
2. Understand what matters and why.
3. Decide what needs attention.
4. Take the next useful action.
5. Learn from the outcome.

The experience is human, clear, calm, capable, thoughtful, confident, warm, precise and progressive. It must not be robotic, noisy, needlessly corporate, aggressive, salesy, overly technical or theatrically AI-themed.

**Desired feeling:** “I understand my business, and I know what to do next.”

## 3. Logo and identity assets

- The primary lockup is the lowercase text wordmark `avenize`.
- Do not require a permanent symbol/icon beside the wordmark.
- The approved A-mark may be used as a secondary app icon, favicon, avatar or compact brand asset where the format requires it; it does not replace the primary text lockup.
- Preserve the supplied logo artwork and proportions. Do not redraw, distort, add effects, or invent alternate marks.
- Maintain sufficient contrast and clear space. Use approved light/dark variants.
- Clay, mockups and visual references are inspiration, not authority to replace the identity.

## 4. Colour system

The brand is forest-and-parchment, supported by restrained dark neutrals and semantic colours.

| Token | Value | Role |
|---|---|---|
| Forest | `#12372A` | Primary brand, navigation, primary actions |
| Parchment | `#F5F1E6` | Main light canvas and text on forest |
| Obsidian | `#101614` | Primary body text and dark surfaces |
| Slate | `#55615C` | Secondary text, quiet borders and supporting UI |
| Emerald | `#0F7A55` | Positive/active brand accent and meaningful success |
| Gold | `#D9A21B` | Sparse highlights only; never a large background or default action |

Rules:
- Forest is the primary brand colour; parchment is its principal light companion.
- Obsidian and slate provide readable hierarchy.
- Emerald supports positive states and selected accents; it does not displace forest as the primary identity.
- Gold is reserved for small, high-signal highlights.
- White may be used where contrast, accessibility or content surfaces require it, but it does not replace parchment as the signature light canvas.
- Semantic red, amber and informational blue are used only to communicate meaning.
- No electric lime, purple/violet AI identity, generic blue-purple signature gradient or arbitrary competing palette.
- All runtime colour use must resolve through canonical `--av-*` tokens. Meet WCAG 2.2 AA contrast.

## 5. Typography

Use a deliberate three-role type system:
- **Editorial display:** Fraunces or Newsreader for expressive, human headlines and selected brand moments.
- **Interface sans-serif:** Plus Jakarta Sans or Inter for product UI, body copy, navigation, forms and controls.
- **Technical/data mono:** JetBrains Mono for code, identifiers and technical values only.

Use available, self-hosted font assets where adopted; provide robust system fallbacks. Do not make CI require an uninstalled font package. Typography must remain legible, calm and consistent. Use sentence case in product UI; reserve all-caps for limited metadata.

## 6. Layout, surfaces and visual language

The identity is editorial, grounded, warm, spacious, human and precise.
- Use clear hierarchy, purposeful whitespace, restrained borders and subtle elevation.
- Cards are meaningful information objects, not decoration.
- Keep business context and next actions visible.
- Use rounded geometry consistently; avoid excessive pills and nested cards.
- Motion should explain state, continuity, direction or progress, and respect reduced-motion preferences.
- Avoid excessive glassmorphism, glow, gradients, holographic UI, ornamental particles and generic AI imagery.

## 7. Photography and illustration

Prefer real people and credible business contexts: founders, operators, teams, customers, work in progress and real environments. Use natural expressions and lighting. Avoid staged handshake imagery, artificial corporate perfection and obviously synthetic people. Product screenshots and illustrations must represent real capabilities; never fabricate customer proof or business data.

## 8. Voice and messaging

Speak plainly, confidently and with empathy. Lead with the business outcome, not the technology.

Preferred language:
- “Your business, in clear view.”
- “See what’s happening.”
- “Know what needs your attention.”
- “Understand what changed.”
- “Know what to do next.”

Avoid generic hype such as “unleash your potential”, “seamless transformation”, “AI-powered business intelligence platform” and “the future of AI-powered business”.

Do not claim capabilities, integrations, outcomes, customer numbers or performance without evidence. Avenize is global; examples, currency and formatting must not imply Nigeria is the only market.

## 9. Product and marketing continuity

The public website, signup, onboarding, application, Sarah, mobile surfaces, documents and campaigns share one identity. Marketing may be more expressive but must not promise an experience the product does not deliver. Business objects should communicate identity, status, relationships, context and next action.

## 10. Governance and enforcement

This constitution outranks historical brand files, old design notes, outdated prompts, stale test snapshots and generated instructions. The canonical brand gate must validate the current tagline, wordmark policy, palette tokens, typography roles and human-first expression. It must not enforce retired slogans, retired colours, retired font choices or unrelated hosting/deployment architecture.

Historical references may remain only when explicitly labelled as retired/provenance and excluded from shipped runtime and active acceptance rules. Any proposed identity change requires an explicit update to this constitution first, followed by synchronized guidelines, design rules, runtime tokens, automated checks and relevant brand assets.

**The governing standard:** Your business, in clear view.
