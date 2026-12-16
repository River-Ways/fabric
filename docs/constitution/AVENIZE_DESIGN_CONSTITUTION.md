# AVENIZE DESIGN CONSTITUTION

**Status:** Governing product-design implementation rules  
**Version:** 4.0  
**Effective:** 2026-12-16  
**Strategic authority:** `docs/brand/AVENIZE_BRAND_STANDARD_1.0.md`  
**Visual identity authority:** `docs/brand/AVENIZE_VISUAL_IDENTITY_STANDARD_1.0.md`

This constitution governs how the Avenize brand is expressed in the product. The Brand Standard defines what Avenize means. The Visual Identity Standard governs how visual candidates are researched, tested and approved. This document governs implementation quality and must not prematurely freeze an unapproved visual identity.

If this document conflicts with the Brand Standard, the Brand Standard takes precedence. If implementation conventions conflict with an explicitly approved visual identity decision, update this constitution and its automated checks through reviewed change control.

---

## D1 — Human progress, expressed through useful experiences

Avenize is **The Home of Human Progress**.

Product design must help people turn intentions, ideas and efforts into meaningful progress. It should help users understand their context, what matters, what they can do and what changed.

The experience should feel human, clear, capable, creative, inclusive, trustworthy and precise. It must not be exclusively business-owner-centric or force every user into one generic dashboard.

## D2 — No unearned visual identity decisions

1. No colour, logo, symbol, typeface, graphic motif, illustration style, animation or sound is automatically canonical because it exists in the repository or appeared in an earlier design.
2. The current runtime identity remains a protected implementation baseline while the new identity is researched and approved.
3. Do not introduce a new production palette, logo or typeface by assumption.
4. Non-production prototypes must be clearly labelled and isolated from canonical production assets.
5. A final visual identity decision requires documented evidence and explicit approval.
6. Customer/workspace branding is a separate tenant-scoped layer and must not overwrite or impersonate the Avenize master brand.

## D3 — Semantic tokens and design-system integrity

1. Runtime styling must use the canonical `--av-*` semantic token system or documented component tokens.
2. Do not create competing token systems or scatter arbitrary colour literals through product components.
3. Brand colour values must map to semantic roles; components should consume roles rather than hard-coded brand hues.
4. Semantic status colours must represent meaning consistently and must not be used as decoration alone.
5. Token names must describe purpose, not merely a particular hex value or current palette.
6. Keep master-brand identity, product semantic colours, chart palettes and tenant customisation distinct but coordinated.
7. Any approved token migration must preserve backward compatibility or include a verified migration plan.

## D4 — Typography and numerical clarity

1. Existing Hanken Grotesk Variable usage is a current implementation baseline, not an irrevocable final brand decision.
2. Do not introduce another production type system until a comparative typography study and approval are complete.
3. Test any candidate for legibility, numeral clarity, currency and unit display, multilingual glyph coverage, performance, fallbacks and licensing.
4. Use tabular numerals where aligned comparison benefits comprehension.
5. Preserve locale-aware number, date, currency and unit formatting.
6. Distinguish actuals, targets, estimates, forecasts and scenarios. Missing data is not zero.
7. Important metrics must expose appropriate source, formula, unit, period, update and uncertainty context.

## D5 — Object-first, context-aware design

1. The primary visual unit is the meaningful work object, not a generic dashboard widget.
2. Important objects make identity, status, relationship, context, ownership and next action understandable.
3. Show relationships and continuity where they help people understand work.
4. Example: Lead → Request → Quote → Accepted → Order → Revenue.
5. Do not force every user or workflow into the same object hierarchy or screen structure.

## D6 — Human language and clear action

Use plain language before technical language. Prefer specific explanations and useful next actions.

A user should be able to understand:
- What is happening?
- Why does it matter?
- What can I do next?
- What will happen if I do it?
- Did it work?

Avoid jargon, unsupported claims, manipulative urgency and generic AI-SaaS phrases. Distinguish suggestions from completed actions and verified information from generated interpretation.

## D7 — Four-state experience contract

Every asynchronous journey distinguishes:

**Loading → Success → Error → Empty**

- Loading uses skeletons for content, small spinners for immediate actions, progress indicators for measurable multi-step work and progressive construction for complex views.
- Success confirms the completed action and exposes the resulting object or next step.
- Error explains the problem and gives a recovery action.
- Empty explains the state and provides a useful first action.

These states must not collapse into a generic spinner or an unexplained “no data” message.

## D8 — Motion and sensory accessibility

Motion communicates direction, continuity, state, progress or completion. It must be purposeful, performant, responsive and respectful of reduced-motion preferences.

No flashing, disorienting movement or ornamental effects that obstruct comprehension. Motion timing and easing are implementation values subject to usability testing, not brand identity decisions in themselves.

Provide non-motion equivalents wherever motion conveys information. Respect `prefers-reduced-motion`.

## D9 — One coherent experience across surfaces

Marketing, signup, onboarding, app, assistant, mobile web, documents, communications and campaigns share one strategic foundation.

The marketing website may be more expressive than product UI, but it must accurately represent the product and must not promise capabilities or outcomes that the shipped product cannot reliably deliver.

Role, responsibility, permissions, workspace, enabled modules, accessibility needs and user choices should inform the experience without hiding authorised capabilities or weakening discoverability.

## D10 — Canonical components and asset ownership

1. Reuse canonical Avenize components before creating new visual primitives.
2. Maintain a searchable inventory of canonical components and brand assets.
3. First-party surfaces must consume canonical, versioned Avenize assets.
4. Customer logos and workspace branding must remain separate from Avenize master assets.
5. Do not duplicate, redraw or modify canonical marks ad hoc.
6. New canonical components require a documented reason, accessibility behaviour, ownership and inventory update.

## D11 — Accessibility release gate

WCAG 2.2 AA is the minimum target for applicable product surfaces.

- Normal text contrast: at least 4.5:1.
- Large text contrast: at least 3:1.
- Non-text UI components and meaningful graphical objects: meet applicable 3:1 contrast requirements.
- Colour is never the only means of conveying information.
- Visible focus states and keyboard operation.
- Accessible names and labels for controls.
- Correct semantic structure and landmarks.
- Reduced-motion support.
- Responsive text, zoom and reflow.
- Test actual foreground/background combinations, including hover, focus, disabled and error states.

Critical accessibility defects in authentication, onboarding, checkout, meetings or core workflows block release.

## D12 — Responsive and adaptive design

Every surface must work across mobile, tablet and desktop. Desktop complexity must not simply be squeezed into a smaller viewport. Support zoom, text scaling, touch targets, keyboard navigation and appropriate density.

## D13 — Evidence-based visual validation

Before an identity or substantial visual-system change is released:
1. Test real specimens across representative routes and user roles.
2. Test light and dark themes where supported.
3. Test dashboards, dense tables, charts, documents, forms and non-dashboard workflows.
4. Test actual contrast pairs and colour-vision differentiation.
5. Test small-size assets and responsive breakpoints.
6. Record screenshots or equivalent rendered evidence.
7. Record reviewer, date, findings, defects and approval.
8. Confirm the implementation matches the approved source assets and tokens.

A successful build or source-code inspection is not proof of rendered visual correctness.

## D14 — Brand constitution and automated enforcement

Automated checks must enforce the currently approved standards, not freeze unapproved or retired visual preferences.

The release gates should verify:
- one authoritative brand and design-standard hierarchy;
- canonical asset references and no unapproved replacement;
- semantic token usage and no uncontrolled competing token system;
- accessibility and reduced-motion safeguards;
- numerical integrity and locale-aware presentation where testable;
- customer/tenant branding isolation;
- truthful metadata and public claims;
- Cloudflare production serving safeguards and Vercel Git deployments disabled.

Do not hard-code a proposed slogan, a specific palette, a particular typeface or an exploratory logo into CI as a permanent rule before its explicit approval. During transition, protect the current production assets while allowing isolated, non-production research.

## D15 — Final acceptance test

A new or materially changed screen must answer yes to all applicable questions:

1. Does it support the Avenize promise of meaningful human progress?
2. Is its purpose immediately understandable?
3. Does it serve the intended user's role and context?
4. Are important objects, relationships and status understandable?
5. Is the next action clear and safe?
6. Are loading, success, error and empty states handled?
7. Are numbers accurate, contextual and appropriately traceable?
8. Does it use semantic tokens and canonical components?
9. Does it preserve the approved identity without inventing new visual rules?
10. Does it work across supported breakpoints and themes?
11. Is it accessible, including keyboard, zoom and reduced motion?
12. Is there rendered evidence for the result?

---

## Implementation quality loop

**FIX → VERIFY → INDEPENDENTLY VALIDATE → CERTIFY → CLOSE**

No production identity replacement, merge or deployment is authorised by this constitution alone. Follow the relevant release and approval process.
