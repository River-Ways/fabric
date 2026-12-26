# AVENIZE BRAND CONSTITUTION

**Status:** Sole active brand authority  
**Version:** 4.0 — 2026-12-25  
**Applies to:** Public website, app, onboarding, Sarah, mobile, documents, campaigns and partner materials

This constitution replaces every prior Avenize brand direction. Earlier brand constitutions, guidelines, visual-system notes, design tokens and agent instructions are historical records only; they must not override this document or be treated as active requirements.

## 1. Brand idea

Avenize is a global Business Operating System that helps people understand and move their businesses forward. The brand should feel human, clear, capable, inviting, grounded and quietly confident.

The internal ambition is **The Home of Human Progress**. It is an internal north star only and must not appear in customer-facing copy, public metadata, marketing, social creative or product UI. The approved public tagline is **Your business, in clear view.** The product category remains **Business Operating System** as a descriptive category, not the public tagline. Do not use “The Avenue for Business” as the brand line.

The product promise is practical: connect people, customers, money and work so a business can see what is happening and know what to do next.

## 2. Wordmark

- The canonical wordmark is the lowercase text-only word **avenize**.
- Do not add a standalone symbol, monogram, badge or legacy icon to the primary wordmark.
- Preserve lowercase form and intentional spacing.
- Do not force uppercase letter spacing or attach a legacy descriptor to the wordmark.
- Icons may exist only as functional UI symbols, never as a competing brand mark.

## 3. Colour system

The identity is forest-green-led, supported by warm parchment, obsidian and slate. Semantic colours communicate state; they do not replace the core identity.

| Token | Value | Purpose |
|---|---|---|
| Forest | `#12372A` | Primary brand, key actions and brand surfaces |
| Parchment | `#F5F1E6` | Warm canvas and light text on forest |
| Obsidian | `#101614` | Primary text and deep surfaces |
| Slate | `#55615C` | Secondary text and supporting information |
| Emerald | `#0F7A55` | Success, progress and positive state |
| Solar gold | `#D9A21B` | Restrained accent and meaningful emphasis |

Use contrast-safe combinations. Do not use retired navy/blue, electric-lime, purple/violet or neutral-black-and-white as the Avenize identity. Customer-configurable accents must remain distinct from the Avenize core palette.

## 4. Typography

Use three self-hosted, version-pinned variable font families with clear roles:

- **Display and editorial:** Fraunces Variable.
- **Product UI, body, navigation and forms:** Plus Jakarta Sans Variable.
- **Technical values, code, identifiers and tabular technical data:** JetBrains Mono Variable.

All three families are bundled from the pinned `@fontsource-variable` packages and loaded locally. No runtime Google Fonts or third-party font CDN requests. Keep the applicable SIL Open Font License files with distributed font assets.

Use tabular numerals for aligned financial data. Test NGN, USD, EUR, GBP, percentages, dates, long translated labels, mobile wrapping and font-loading failure. System fonts are resilience fallbacks only, not the canonical type system.

Do not use Hanken Grotesk, Geist, Google Sans, Inter or unapproved system-font stacks as Avenize's canonical runtime typefaces.

## 5. Motion and experience

Motion should make the product feel alive, responsive and welcoming—not decorative. It communicates state, continuity, progress and completion. Respect reduced-motion preferences and preserve accessibility, responsiveness and performance.

## 6. Brand voice

Avenize speaks plainly and respectfully. Lead with business outcomes, not technical complexity or AI theatre.

Prefer specific, useful statements. Avoid inflated claims, fabricated metrics, guaranteed outcomes, unsupported superiority claims and generic AI marketing language.

## 7. Application

This constitution applies consistently to the public website, pre-signup experience, onboarding, authenticated application, Sarah, mobile surfaces, email, social creative, partner materials and product documents. Marketing may be more expressive but must remain recognisably Avenize.

## 8. Governance and enforcement

- This file is the sole active brand authority.
- Runtime tokens, typography, wordmark, public metadata, marketing templates and automated checks must agree with it.
- CI must fail when retired identity rules, fonts, palettes or primary logo assets are reintroduced into active runtime surfaces.
- Historical documents may preserve retired decisions for provenance, but must be clearly labelled historical and must never be used as implementation requirements.
- A brand change requires an explicit revision to this constitution and corresponding runtime evidence.
