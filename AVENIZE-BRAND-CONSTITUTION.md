# AVENIZE BRAND CONSTITUTION
**Version:** 4.0  
**Status:** Governing brand identity law  
**Effective date:** 28 December 2026  
**Scope:** Avenize brand identity across the public website, authenticated app, onboarding, Sarah, native surfaces, documents, campaigns and brand assets.

This document governs Avenize brand identity, naming, public messaging, logo behaviour, palette and typography. It updates the brand identity rules previously recorded in version 3.0; it does not replace the existing Design Constitution, UX/UI standards, Visual System standards or the Avenize Experience Engineering Constitution (AEEC). Those documents remain authoritative for their respective domains. AEEC adds cross-surface experience requirements, evidence, implementation governance and certification; it does not replace the domain constitutions. Where standards overlap, the specific domain authority governs its domain, while the brand identity rules in this document remain binding for brand expression.

## 1. Identity

- **Name:** avenize
- **Internal ambition:** The Home of Human Progress (internal only; never use as a public-facing brand line).
- **Public tagline:** Your business, in clear view.
- **Product message:** See what is happening and know what to do next.
- **Essence:** Human progress, made simple.
- **Promise:** Help people understand what is happening, manage what matters and make measurable progress.
- **Audience:** People and organisations everywhere, across industries, roles, abilities, devices and levels of technical experience.
- **Personality:** Clear, human, capable, calm, confident, practical, inclusive and trustworthy.

The desired user feeling is: **“I understand what is happening, and I know what to do next.”**

The identity is not a generic SaaS dashboard, an AI aesthetic, or a visual imitation of another company. It is Avenize.

## 2. Governing visual direction

**Avenize Kinetic Clarity — Archival Civic Ledger Synthesis** is the governing visual direction.

Its character combines:
- the speed and precision of a modern operational command centre;
- the gravitas and clarity of archival civic ledgers;
- the warmth of parchment and natural stone;
- the composure of architectural massing and generous breathing room;
- the energy of meaningful, live progress.

The interface must feel ambitious and precise without becoming intimidating, decorative, noisy or difficult to use. Forest anchors the identity; parchment keeps the experience welcoming and readable; obsidian and slate establish clear information hierarchy.

## 3. Colour constitution

The canonical system is forest-led with parchment work surfaces. The six approved brand tokens below are fixed and may not be substituted. All runtime colour must resolve through semantic tokens; any change requires an explicit constitution revision and design review.

### Core palette

| Token | Value | Purpose |
|---|---|---|
| Forest | `#12372A` | Brand, headers, navigation and primary buttons |
| Parchment | `#F5F1E6` | Default page background, reading surfaces and text on forest |
| Obsidian | `#101614` | Primary body text and dark contrast surfaces |
| Slate | `#55615C` | Secondary text and subdued interface information |
| Emerald | `#0F7A55` | Success, verified progress and meaningful status |
| Solar Gold | `#D9A21B` | Important emphasis and verified milestones |

### Semantic states

Success, warning, danger and information are semantic states, not decorative colours. They must each have approved accessible foreground/background combinations and must never rely on colour alone. Emerald is not a blanket success colour for every decorative element; gold is not a generic warning substitute.

### Colour rules

1. Use the six approved tokens, never raw palette values in product components.
2. Forest is the brand anchor for headers, navigation and primary actions; primary button text is parchment.
3. Parchment is the default page background and primary reading surface; body text is obsidian.
4. Slate is reserved for secondary text and subdued information.
5. Emerald indicates meaningful progress, verified status or active success. Use restrained motion; never pulse continuously.
6. Gold is scarce. Reserve it for high-value milestones, important emphasis and the verification seal.
7. Gradients, glassmorphism, neon glow, purple/blue AI gradients and arbitrary rainbow palettes are prohibited.
8. Customer-owned brand previews may display tenant-supplied colours in isolated business-brand surfaces; they must never alter the Avenize wordmark, global shell, system tokens or consent UI.
9. Any future light presentation must use the same palette roles and token system; it must not introduce an independent brand.
10. All text and controls must meet WCAG 2.2 AA contrast requirements, with non-text contrast and focus visibility tested.

## 4. Typography constitution

Three type families have distinct, non-interchangeable roles.

| Role | Typeface | Use |
|---|---|---|
| Editorial display | Newsreader | Editorial headlines, major narrative statements and selected campaign moments |
| Product interface | Plus Jakarta Sans | Navigation, body text, labels, controls, forms, tables and general product UI |
| Operational data | JetBrains Mono | Financial streams, transaction references, codes, timestamps and precise telemetry |

Rules:
1. Use self-hosted, pinned font assets in production. Do not rely on Google Fonts network availability at runtime.
2. Provide robust system fallbacks.
3. Do not use display serif for dense operational controls or long data tables.
4. Do not use monospace for ordinary paragraphs or general navigation.
5. Do not introduce Hanken Grotesk, Manrope, Inter, Geist or another family as a parallel Avenize primary typeface. Inter may only be a documented system fallback where appropriate.
6. Font weights, sizes, line heights and responsive scales must be defined centrally.
7. Typography must remain legible at mobile sizes and under user text scaling.

## 5. Layout, shape and materials

- Use disciplined architectural slabs with crisp, low-radius corners.
- Separate modules with generous structural gutters, responsive to viewport width.
- Use hairline rules and clear alignment to express hierarchy.
- Prefer solid, tactile surfaces over floating-card piles, blur, translucent glass or excessive shadows.
- Use subtle basalt or parchment texture only where it improves material character; never compromise text clarity, performance or accessibility.
- Use a consistent spacing scale based on a 4px unit and a centrally defined radius scale.
- The canonical runtime spacing scale is 4 / 8 / 12 / 16 / 24 / 32 / 48 / 64 / 96 / 128px; semantic radius values are 8 / 12 / 16 / 24px.
- Canonical motion durations are 100ms feedback, 200ms interaction, 280ms structural transition and 360ms emphasis, using the shared standard easing token.
- Shared buttons, inputs, selectors, checkboxes and switches have a 44px minimum interaction target; icon-only buttons have a 44px minimum inline size. This is the Avenize enhanced touch target standard, above the WCAG 2.2 AA 24px minimum where applicable.
- Dense operational data must remain scannable, with deliberate grouping and clear column alignment.
- Mobile is a first-class composition, not a shrunken desktop layout. Prioritise one clear task at a time and preserve essential actions.

## 6. Component law

Every product surface must use the canonical design tokens and approved shared primitives for:
- buttons and action hierarchy;
- text fields, selectors, validation and forms;
- navigation, tabs, breadcrumbs and command hierarchy;
- cards, architectural slabs, panels and dividers;
- tables, lists, financial streams and telemetry;
- dialogs, drawers, popovers and notifications;
- loading, success, error, empty and disabled states;
- charts, status indicators and progress displays;
- onboarding, invitations, permissions and settings.

A module or industry may introduce domain-specific information architecture and workflows. It may not create a separate brand, palette, typography system, spacing language or incompatible component library.

## 7. Signature verification seal

The civic-ledger verification seal is an Avenize signature motif.

It represents a consequential event that has been verified—not generic decoration. It may appear for completed approvals, reconciliations, verified milestones, trusted records and other events with a meaningful audit trail.

The seal must:
- communicate what was verified and, where useful, by whom and when;
- never imply verification if the underlying operation has not succeeded;
- remain legible without animation or colour;
- use solar gold sparingly with approved contrast;
- have a restrained stamp-press confirmation motion, with reduced-motion behaviour.

## 8. Motion and interaction

Motion should feel spring-loaded at the point of interaction and weighted when architectural surfaces change state.

- Use short, purposeful transitions for controls and feedback.
- Use deliberate slide/settle motion for major panels and context changes.
- Confirmation impacts must be brief and tied to successful outcomes.
- No animation may delay task completion, conceal state, create layout instability or run continuously without purpose.
- Respect `prefers-reduced-motion`; provide equivalent non-motion feedback in both CSS and JavaScript animation engines.
- JavaScript animation durations and easing must resolve through the canonical `--av-motion-*` and `--av-ease-standard` tokens; no independent literal timing values.
- Motion controllers must respond to preference changes during a session and stop active motion immediately when reduced motion is enabled.
- Scroll smoothing, where enabled, uses the separately governed `--av-motion-scroll` token.
- All interactions must support keyboard, touch and assistive technology.
- Loading, success, error and empty states must be explicit. Never show success before the server confirms success.

## 9. Product experience principles

1. **Clarity before density:** high information density is permitted only when hierarchy makes it understandable.
2. **Actionable understanding:** every important screen should make status, context and next action apparent.
3. **Human language:** use everyday language, not unexplained technical jargon.
4. **Object-first:** make business objects, their identity, status, relationships and next action understandable.
5. **Industry-native adaptability:** adapt workflows and information architecture to real industries, sub-industries, business types and roles without fragmenting the master identity.
6. **Personal relevance:** users should see the work, tools and information relevant to their responsibilities and permissions.
7. **Trust:** never disguise errors, fabricate progress, or present unavailable capabilities as working.
8. **Performance:** visual effects must not compromise startup, responsiveness, low-end devices or constrained networks.

## 10. Accessibility and responsive acceptance

Every component and screen must:
- satisfy WCAG 2.2 AA;
- expose visible keyboard focus and logical focus order;
- provide labels, descriptions and useful error messages;
- support keyboard and touch interaction;
- avoid colour-only meaning;
- support reduced motion and zoom/text scaling;
- preserve usable layouts at narrow mobile widths and large desktop widths;
- maintain adequate target sizes and spacing;
- be tested with representative assistive-technology semantics.

Accessibility is a release requirement, not a later enhancement.

## 11. Brand and content law

Use the lowercase text-only `avenize` wordmark as the primary marketing identity. The approved lowercase `a` wave monogram is a secondary app mark for app icon, favicon, PWA/native launcher, watch icon and selected secondary placements only. It must use the approved uploaded artwork and must never be permanently locked to the primary wordmark. Do not invent alternate geometry or revive the retired three-plane navy/blue/cyan mark.

The public tagline is **Your business, in clear view.** The Home of Human Progress is an internal ambition only and must not appear as public-facing copy. Product category descriptions such as Business Operating System may explain the product but do not replace the public tagline.

Writing must be direct, warm, useful and honest. Avoid intimidating, robotic, exaggerated, sales-heavy or needlessly technical language.

## 12. Engineering enforcement — executable law

This constitution must be enforced in code and CI, not merely documented.

### Required enforcement controls

1. One canonical token source and one canonical runtime stylesheet entry.
2. All runtime components consume semantic tokens; raw palette values and arbitrary font declarations fail the design gate.
3. All shipped surfaces load the approved self-hosted font families and role mappings.
4. The brand gate verifies the canonical wordmark/brand metadata, token source, font assets, stylesheet wiring and prohibited legacy layers.
5. The design gate scans shipped application source and styles for unauthorized colours, typography, radii, spacing, shadows, gradients, effects and component overrides.
6. Component-level tests verify semantic states, focus, keyboard operation, reduced motion and responsive behaviour.
7. Visual regression coverage includes public landing, signup/sign-in, onboarding, core authenticated workspace, CRM and representative data-heavy screens at mobile and desktop sizes.
8. CI must run negative-control tests: deliberately introduce an unauthorized colour, font, duplicate token source and missing focus/reduced-motion behaviour; each must make the relevant gate fail.
9. A passing documentation check alone is not design certification. Certification requires runtime evidence from the built application.
10. New screens and modules cannot bypass these checks by adding local CSS, inline styles, utility classes or a second design library.

### Existing debt

Existing violations are not approved exceptions. The audit must inventory them, classify them by severity and establish a removal sequence. CI may use a temporary, explicit debt baseline only when each entry identifies the file, rule, owner, rationale and removal target. New violations must always fail. Baselines must shrink and may not be silently regenerated to hide regressions.

### Exceptions and changes

An exception requires a written rationale, affected surface, accessibility/performance impact, approver and expiry/review date. No agent or developer may approve its own exception. Palette, typography, logo and core component changes require a versioned constitution amendment and corresponding tests.

## 13. Definition of done

A design change is complete only when:
- it follows this constitution;
- its implementation uses the canonical token and component foundations;
- responsive and accessibility checks pass;
- visual regression evidence is captured and reviewed;
- negative-control enforcement tests still prove the gates detect violations;
- any exception is explicitly approved and recorded;
- independent validation confirms the exact commit.

The required delivery sequence is:

**FIX → VERIFY → INDEPENDENT VALIDATE → CERTIFY → CLOSE**

No visual work is considered complete because it looks correct in one screenshot or because its author says it is complete.

## 14. Supremacy and replacement

This document supersedes and replaces the former separate Avenize brand and design constitutions. The former constitution files must be removed from the active repository. Duplicate or stale guidelines must either be removed or reduced to a short pointer to this document. Historical references may remain only in version history or clearly labelled archival records and must never be loaded by runtime code or treated as active policy.

Any conflict is resolved in favour of this constitution until a formally reviewed, versioned amendment is approved.
