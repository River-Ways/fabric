# AVENIZE BRAND CONSTITUTION

**Status:** Governing brand law  
**Version:** 4.0  
**Effective:** 2026-12-25

This is the single governing source for the avenize identity across the public website, application, onboarding, Sarah, mobile surfaces, documents, campaigns and product communications. Older brand constitutions and visual rules are superseded by this document.

## 1. Identity

- **Brand name:** `avenize` — always lowercase in the wordmark and brand voice.
- **Category:** The Business Operating System.
- **Brand thought:** The Home of Human Progress.
- **Product promise:** Make the state of a business easier to understand, and make progress easier to achieve.
- **Experience principle:** Connected progress.

The wordmark is text-only: `avenize`. Do not add a standalone symbol, abstract mark, letterform icon, road motif or decorative monogram. Product and company meaning comes from the name, typography, colour, language and behaviour together.

## 2. Product character

avenize is human, clear, calm, capable, connected, thoughtful, confident, warm and precise. It should feel like a useful place to run a business, not a control room or a technology demo.

The experience must be approachable to people with no technical background. Use plain daily language. Explain outcomes and next steps before exposing technical concepts.

## 3. Colour constitution

| Role | Name | Value |
|---|---|---|
| Primary | Forest | `#12372A` |
| Base surface | Parchment | `#F5F1E6` |
| Deep text | Obsidian | `#101614` |
| Secondary text | Slate | `#55615C` |
| Positive/status | Emerald | `#0F7A55` |
| Accent | Solar gold | `#D9A21B` |

Forest leads the identity. Parchment is the warm working surface. Obsidian carries readable contrast. Slate supports secondary information. Emerald is used for meaningful positive states and status pulses. Solar gold is a restrained accent for emphasis, milestones and selected highlights.

Do not bring back the former navy/electric-blue/cyan identity, electric-lime accents, purple AI gradients or neutral-black-only brand system. Semantic colours remain semantic: warning is amber, danger is red, and status colour must never be the only way information is conveyed.

## 4. Typography

Use distinct, intentional roles:

- **Display/editorial:** Fraunces, with Newsreader and system serif fallbacks.
- **Interface/body:** Plus Jakarta Sans, with Inter and system sans-serif fallbacks.
- **Numeric/technical:** JetBrains Mono, with system monospace fallbacks.

Display type should feel editorial and human without reducing legibility. Interface type must remain clear at small sizes and across languages. Numeric type uses tabular figures where alignment matters. Do not load or reference Hanken Grotesk, Geist or Google Sans as the Avenize runtime identity.

A font family may be named in a stack only when the runtime has a resilient fallback. Self-host and license-check font assets before making a family a mandatory bundled dependency.

## 5. Wordmark and assets

The only primary wordmark is lowercase text: `avenize`.

- No standalone icon or symbol.
- No stylized A, road, stacked planes, gradient mark or monogram.
- On light surfaces use forest or obsidian text.
- On dark forest surfaces use parchment text.
- Keep clear space and readable sizing; never distort or outline the wordmark.
- App icons and favicons may use the same wordmark on a simple solid field; do not invent a separate icon identity.

## 6. Surfaces and interface

The product is warm, composed and useful. Prefer parchment and elevated parchment surfaces, fine slate-tinted borders, restrained shadows, clear hierarchy and meaningful whitespace. Avoid cold white/black-only surfaces, excessive glass, glow, neon, gradients and decorative dashboard clutter.

Business objects should communicate identity, status, relationship, context and next action. The home surface should orient people, surface what needs attention, explain why it matters and make the next action obvious.

## 7. Motion

Motion communicates arrival, connection, progress, state change and completion. Use purposeful timing: fast feedback around 100 ms, ordinary transitions around 200 ms, structural transitions around 280 ms and emphasis around 360 ms. Keep motion calm and coherent; respect `prefers-reduced-motion` and never make essential information depend on animation.

## 8. Voice and language

Use plain, direct language:
- “Here’s what changed.”
- “This needs your attention.”
- “Your next step is clear.”
- “Your work is saved.”

Avoid jargon, AI theatre, inflated promises, false urgency and unexplained system terminology. Do not imply that an operation succeeded until the system confirms it.

## 9. Human progress and industry adaptability

The core experience remains consistent while workflows adapt to the business's industry, size, roles, goals and operating context. Recommendations must be explainable and owner-approved. Do not silently add paid capabilities, activate integrations or change entitlements.

## 10. Enforcement

This constitution supersedes previous brand documents and runtime palettes. The release gate must check the effective runtime styles, wordmark assets, metadata, mobile theme and font loading. A passing test must prove the new identity is active; it must not merely remove a failing assertion.

No legacy brand rule may override this document. Exceptions require explicit owner approval and a recorded rationale.
