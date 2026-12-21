# AVENIZE CONSTITUTION
**Status:** Binding product identity and experience authority  
**Version:** 1.0.0  
**Effective:** 2026-12-21  
**Scope:** Every Avenize surface, public and authenticated; web and native; every module, role, industry, workflow, shared component, generated asset and AI-assisted contribution.

## 1. The purpose
Avenize is **The Home of Human Progress**. It exists to help people and businesses understand where they are, see what matters, and move forward with confidence. The product must make business easier to manage and understand without requiring technical knowledge.

The experience must be personal, globally usable, inclusive, trustworthy and measurably useful. It must adapt to the user's work, role, business type, industry, responsibilities and enabled capabilities without becoming a generic dashboard or a maze of modules.

## 2. Constitutional authority
This is the sole authority for Avenize brand identity, visual language and product experience. Implementation guidance, design tokens, components, reference libraries, agent skills and local preferences are subordinate.

The engineering/security governing constitution remains authoritative for engineering safety, data, infrastructure, security and release governance. This document does not override it.

No legacy constitution, screenshot, external product, CSS file, component or AI agent may silently establish a competing identity. When a conflict is found, record it, follow this constitution and remove the conflicting implementation. Do not weaken this constitution to preserve legacy code.

## 3. Non-negotiable experience laws
1. **Human before technology.** Speak to people in plain everyday language. Technology and AI are capabilities, not the identity.
2. **Clarity before decoration.** Every visual element must improve comprehension, orientation, trust or action.
3. **Progress must be tangible.** Help users understand what changed, why it matters and what useful next step is available.
4. **One connected product.** People, customers, money, work, information and decisions should connect through understandable business objects and workflows.
5. **Industry-native adaptability.** Preserve a coherent universal core while adapting terminology, workflows, objects and guidance to the user's actual business context.
6. **Personal, not presumptive.** Respect role, permissions, workspace boundaries, entitlements, privacy and user choice. Explain unavailable actions; never imply access the user does not have.
7. **Accessible by default.** Target WCAG 2.2 AA. Accessibility is a product requirement, not a polish phase.
8. **Mobile is first-class.** Design for touch, small screens, safe areas, variable connectivity and constrained attention; do not merely shrink desktop.
9. **Trust is visible.** Show meaningful status, provenance, ownership, permissions, saved state and recovery paths.
10. **Evidence over assertion.** A page is not compliant because a document or test says so. Verify rendered behavior and actual computed styles.

## 4. Brand identity
- Brand name: **Avenize**.
- Brand idea: **The Home of Human Progress**.
- The brand expresses human capability, connection, clarity, inclusion and forward movement.
- The identity is a single system across marketing, onboarding, application, native surfaces, communications and generated materials.
- A text-led wordmark is the default direction. Do not invent or reintroduce a symbol without an approved brand decision.
- Green is the leading brand colour direction. Exact shades and supporting neutrals must be governed by the canonical token file and an explicit approval record; do not infer or independently invent new palette values. The current runtime green (#157342) is a migration candidate reused from the existing semantic-success token, not an approved final brand shade; the constitution gate remains blocked until the approval register is explicitly approved.
- Colour must communicate brand or meaning, never compensate for weak hierarchy. Semantic success, warning, danger and information colours remain distinct from brand identity.
- Typography, logo geometry, colour values and motion are tokenized or asset-governed. No parallel local brand systems.

## 5. Visual language
The interface should feel clear, confident, human, considered and alive without visual noise. Use hierarchy, typography, spacing, alignment, contrast and purposeful motion before effects.

- Prefer meaningful content surfaces over decorative card accumulation.
- Use consistent spacing and responsive layout tokens.
- Use borders, radius, elevation and overlays consistently; avoid nested containers without a clear information reason.
- Avoid gratuitous gradients, glow, glass, ornamental 3D, particles and perpetual animation.
- Charts must answer a real user question and explain context, change, implication and action.
- Icons must be consistent, recognizable and labelled when their meaning is not obvious.
- Never use colour as the only carrier of meaning.

## 6. Interaction and content
Every important interaction must make clear what happened, whether it worked, what happens next and how to recover. Use plain language, specific labels and actionable error messages. Never expose raw stack traces, internal identifiers or provider jargon to ordinary users.

Design meaningful states where applicable: first-use, loading, empty, populated, refreshing, processing, success, error, partial/degraded, offline/reconnecting, permission-restricted, not-found, no-results, disabled, destructive confirmation, undo/recovery, searching and filtered-empty.

Preserve user work. Confirm destructive actions. Make save status explicit. Do not silently discard input or fail silently.

## 7. Responsive and accessible behavior
Every surface must be checked at supported mobile, tablet and desktop widths. Touch targets should meet WCAG 2.2 AA target-size requirements or documented exceptions. Keyboard navigation, visible focus, semantic structure, accessible names, contrast, announcements, zoom/reflow and reduced-motion behavior are mandatory.

Respect prefers-reduced-motion. Motion must communicate cause, state, continuity or progress and must never delay ordinary work.

## 8. Design tokens and implementation
The canonical token source is `src/styles/avenize-design-constitution.css` (token stylesheet only; its filename does not grant constitutional authority). All product styles must consume its approved tokens through the shared brand layer.

No hard-coded brand colours, font families, spacing scales, radii, shadows or motion timings in product components when a canonical token exists. Exceptions require a documented reason and narrow scope. Provider-owned marks (for example OAuth logos) may use their official colours only within the provider mark.

Shared components are the default. New primitives require evidence that existing components cannot satisfy the need. Component contracts must include relevant focus, hover, pressed, disabled, loading, error and responsive states.

## 9. Reference and research policy
External products, libraries, screenshots and design references are research inputs, never authorities. Extract principles, validate them against user needs and accessibility, then express them through Avenize's own tokens and components. Never copy another brand's identity or exact proprietary composition.

## 10. Enforcement and definition of done
A design change is complete only when:
- it complies with this constitution;
- it uses canonical tokens and shared components;
- relevant states and responsive behavior are implemented;
- accessibility and reduced-motion requirements are checked;
- automated constitution gates pass;
- negative controls prove the gates detect known violations;
- rendered UI is reviewed in a real browser at representative viewports;
- evidence and justified exceptions are recorded.

A failed mandatory gate blocks merge and release. A skipped or unverified check is not a pass. A false-positive exception must be explicit, scoped, owned and time-bounded.

## 11. Amendment control
Amendments require a written proposal describing user benefit, evidence, affected surfaces, token/component impact, accessibility impact, migration plan and verification. AI agents and contributors may propose amendments but may not silently change constitutional rules or approval status.
