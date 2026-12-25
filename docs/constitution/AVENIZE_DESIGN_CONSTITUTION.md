# AVENIZE BRAND & DESIGN CONSTITUTION

**Status:** Sole authoritative visual and brand constitution  
**Version:** 4.0 — 2026-12-25  
**Supersedes:** All prior neutral-first, navy/blue, Hanken-only, Inter, Geist and Google Sans brand/typography rules.

This document is the single source of truth for Avenize's visual identity across marketing, public pages, app, onboarding, Sarah, mobile, documents and campaigns. If code, older documents, agent skills or design artifacts conflict with this constitution, this constitution wins. Do not preserve a legacy rule for compatibility; migrate its consumers and remove the obsolete rule.

## 1. Brand idea

Avenize is **The Avenue for Business**: a clear, connected way for people to understand their business and move work forward.

The product should feel human, calm, capable, inviting, thoughtful, confident, warm and precise. AI is a capability, never the visual identity. The desired user feeling is: **“This is my app for me and my business.”**

The wordmark is lowercase text-only: `avenize`. Do not add a symbol or icon to the canonical wordmark.

## 2. Canonical colour system

| Token | Value | Role |
|---|---|---|
| Forest | `#12372A` | Primary brand, navigation, key actions |
| Parchment | `#F5F1E6` | Warm light canvas |
| Obsidian | `#101614` | Dark surfaces and high-contrast text |
| Slate | `#55615C` | Secondary text and quiet UI |
| Emerald | `#0F7A55` | Positive state and active progress |
| Solar Gold | `#D9A21B` | Selective emphasis and meaningful highlights |

Use these as semantic design tokens, not scattered literals. Green is the brand foundation; gold is an accent, not a competing primary. White may be used for legibility and surfaces. Red and amber remain semantic warning/error states only.

Retired identity treatments: black/white neutral-first as the primary brand, navy/blue primary identity, electric-lime accents, blue-violet gradients, purple AI treatments, excessive glass and decorative glow.

## 3. Typography — approved families and roles

- **Display and editorial headings:** Fraunces Variable. Use with restraint for expressive page titles, campaign/editorial moments and selected high-level headings.
- **Product UI, body, navigation and forms:** Plus Jakarta Sans Variable. This is the default interface family.
- **Technical values, code, identifiers and tabular technical data:** JetBrains Mono Variable. Use only where a monospaced distinction improves comprehension.

Do not use Hanken Grotesk, Inter, Geist, Google Sans, system-font stacks as a deliberate design choice, or any other unapproved Latin UI family. System fonts may remain only as last-resort rendering fallbacks after the approved self-hosted face.

All approved fonts must be self-hosted, version-pinned, licensed, bundled and verified. No runtime Google Fonts or third-party font CDN requests. Include the applicable SIL Open Font License files with distributed font assets.

Weight guidance: display 500–700; UI/body 400–600; technical 400–500. Use tabular numerals for aligned financial data. Test NGN, USD, EUR, GBP, percentages, dates, long translated labels and mobile wrapping.

## 4. Layout and surfaces

Use an intentional hierarchy, generous but purposeful spacing, clear relationships and readable density. The product is a connected business operating system, not a generic dashboard template.

- Parchment and warm neutral surfaces are the default light environment.
- Obsidian/forest surfaces provide deliberate depth and dark contexts.
- Forest anchors navigation and primary actions.
- Emerald communicates active progress, health and completion.
- Solar gold is reserved for selected emphasis.
- Borders clarify grouping and controls; shadows are subtle and purposeful.
- Avoid decorative gradients, glassmorphism, neon and visual noise.

## 5. Motion and interaction

Motion communicates arrival, connection, direction, progress, continuity, completion or change. It should make the product feel alive and inviting without slowing work.

- Immediate feedback: about 100ms.
- Normal interaction: about 200ms.
- Structural transitions: about 280ms.
- Emphasis: about 360ms.
- Standard easing: `cubic-bezier(.2, 0, 0, 1)`.

No bounce, flashing, ornamental particles or gratuitous movement. `prefers-reduced-motion` is mandatory.

## 6. One identity across every surface

Marketing, public discovery pages, pricing, legal pages, signup, onboarding, app, Sarah, mobile and documents must share the same brand foundation and approved font assets. Public static HTML is part of the product surface and is not exempt.

## 7. Human language and business objects

Use plain daily language before technical language. Make business objects and their relationships understandable: customer → request → quote → order → payment → revenue. Each important object should show identity, status, context, owner and next action.

## 8. Accessibility and responsive release gate

WCAG 2.2 AA minimum: 4.5:1 contrast for normal text, visible focus, accessible icon-only controls, associated labels, keyboard navigation, one main landmark per page and reduced-motion support. Design mobile-first across phone, tablet and desktop. Critical accessibility defects block release.

## 9. Enforcement and migration law

`scripts/check_brand_constitution.py` is mandatory CI. It must scan shipped `src/`, `public/`, HTML, CSS, package font imports and font asset presence. It must reject retired font families and legacy brand tokens in runtime surfaces, and verify approved local font files and license files. Historical migration notes may mention retired names only when explicitly marked historical; they must never be imported or shipped.

When a conflict is found: migrate the consumer, remove the obsolete token/file/reference, add a regression check, and verify the actual build. Do not keep two active constitutions.

## 10. Definition of done

A brand migration is complete only when all app and public surfaces use this constitution, approved fonts are self-hosted and loaded, retired font assets and runtime references are removed, the checker covers public and app surfaces, build and tests pass, and an independent scan finds no active legacy constitution. A source edit alone is not certification.
