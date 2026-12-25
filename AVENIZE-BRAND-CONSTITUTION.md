# Avenize Brand Constitution

**Status:** Governing brand law  
**Version:** 4.0  
**Effective:** 2026-12-25

This document governs the Avenize identity across the public website, product application, onboarding, native applications, documents, campaigns and generated brand assets.

## 1. Brand definition

Avenize is a **Business Operating System**: one connected place for customers, money, people and work. It helps people understand the state of the business and move the next important thing forward.

Brand principles: human progress, connected work, clarity, trust and useful momentum.

## 2. Wordmark and logo

- The primary wordmark is lowercase, text-only **avenize**.
- Do not place the symbol beside or inside the primary wordmark in navigation or public marketing headers/footers.
- The approved standalone artwork is supplied in two source treatments: `public/brand/avenize-mark-dark.jpg` and `public/brand/avenize-mark-light.jpg`.
- Use the dark treatment on light surfaces and the light treatment on dark surfaces only where the source artwork provides the correct contrast.
- Do not redraw, crop, recolour or substitute the uploaded source artwork.
- Customer logos remain customer branding and must never be replaced by the Avenize mark.

## 3. Colour system

| Token | Value | Role |
|---|---|---|
| Forest | `#12372A` | Primary brand, navigation, key actions |
| Parchment | `#F5F1E6` | Primary light surface and contrast text on forest |
| Obsidian | `#101614` | Primary text |
| Slate | `#55615C` | Secondary text |
| Emerald | `#0F7A55` | Success, progress and positive state |
| Solar gold | `#D9A21B` | Attention and emphasis |

Use semantic danger and warning colours only for their meaning. Do not revive the retired neutral-first black/white identity or electric-lime/purple AI treatment.

## 4. Typography

Avenize uses a self-hosted variable-font system:

- **Fraunces** for editorial display and marketing headlines.
- **Inter** for product UI, body text and numeric business data. Plus Jakarta Sans is an approved alternative only when separately bundled and reviewed.
- **JetBrains Mono** for code, technical identifiers and data that benefits from fixed-width alignment.

Font files are bundled with the application and static marketing assets. Do not introduce third-party runtime font requests. Keep the typography hierarchy restrained and accessible.

## 5. Visual language

Avenize is forest-led, warm, editorial and human. Prefer parchment surfaces, clear hierarchy, purposeful borders, restrained elevation, real business context and object-focused layouts.

Avoid purple AI gradients, excessive glass, glowing blobs, decorative metric walls, card-within-card nesting and ornamental icon noise.

## 6. Motion and interaction

Motion communicates arrival, connection, direction, progress, completion or change. It must be purposeful, responsive and consistent across product and marketing surfaces. Respect `prefers-reduced-motion`.

## 7. Voice

Use plain, confident language. Explain business outcomes and next actions before technology. Do not present Avenize as an AI novelty or use technical language where ordinary language is clearer.

## 8. Enforcement

The Brand Constitution gate must check the canonical wordmark, uploaded source artwork, approved palette, self-hosted typography, asset pipeline and controlled release route. The generated web, PWA, Android, iOS and social assets must pass the asset validator before a build is considered ready.

A code change is not certified merely because it is committed. Build, test, visual validation and release status must be reported separately.
