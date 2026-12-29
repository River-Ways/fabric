# Avenize Design System Constitution

**Status:** Governing implementation companion to `AVENIZE-DESIGN-CONSTITUTION.md`  
**Version:** 1.1  
**Effective:** 2026-12-28

This document translates the Avenize UX/UI Constitution into implementation-level design rules. It does not replace the Constitution. When a rule conflicts with the Constitution, the Constitution wins.

## 1. Design hierarchy

Avenize design decisions follow this domain-aware order:

1. `AVENIZE-DESIGN-CONSTITUTION.md` — UX, interaction, information architecture, accessibility and usability.
2. `AVENIZE-BRAND-CONSTITUTION.md` — naming, public messaging, logo hierarchy, palette and typography.
3. `docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md` — product visual implementation and component styling.
4. `docs/constitution/AVENIZE_VISUAL_SYSTEM_V1.md` — operational visual-system patterns and responsive density.
5. Canonical runtime tokens and shared components — implementation of the domain standards.
6. This `DESIGN.md` — practical implementation companion.
7. Evidence-based UX research and established platform guidance.
8. Carefully selected external references.
9. Local implementation preference.

A higher-ranked document does not take over another document's domain. Brand rules govern brand expression; UX rules govern interaction and usability; product design rules govern visual implementation; the Visual System operationalizes them; AEEC governs evidence, cross-surface engineering and certification. External references are inputs, not authorities.

External references are inputs, not authorities.

## 2. Core experience

Every screen must make these questions easy to answer:

- Where am I?
- What matters now?
- What can I do next?

The interface should reduce cognitive work before adding visual decoration.

Primary design qualities:

**human · simple · calm · clear · capable · thoughtful · empathetic · premium · intelligent · alive**

## 3. Visual language

### Surfaces
- Forest-led with parchment work surfaces; obsidian and slate establish hierarchy, while emerald and solar gold are reserved for meaningful status and emphasis.
- Use hierarchy through contrast, spacing and elevation rather than decoration.
- Avoid excessive glass, glow, gradients, nested cards and ornamental effects.
- A surface exists to group meaningful information or action.

### Typography
- Plus Jakarta Sans is canonical for product UI, Newsreader for editorial display, and JetBrains Mono for operational data.
- Use sentence case.
- Establish hierarchy through size, weight, line-height, tracking and measure.
- Numeric business data may use tabular figures where useful.
- Never use typography as decoration at the expense of comprehension.

### Spacing
- Use the Avenize spacing tokens and 4px base grid.
- Prefer consistent rhythm over one-off pixel adjustments.
- Dense business views may be compact, but must retain clear grouping and touch usability.

### Radius and elevation
- Use canonical Avenize radius and elevation tokens.
- Avoid excessive rounded containers and card-within-card nesting.
- Elevation communicates hierarchy, not status or decoration.

## 4. Components

Prefer canonical shared components before creating new primitives.

Every reusable component should define, where relevant:

- default;
- hover;
- focus-visible;
- pressed;
- disabled;
- loading;
- success;
- error;
- empty;
- selected;
- permission-restricted;
- reduced-motion behavior.

A new component requires a reason that cannot be satisfied by an existing primitive.

## 5. Business-object design

Business objects are first-class UI units.

Where relevant, expose:

**identity → status → relationship → context → next action**

Object surfaces should make relationships visible instead of forcing users to navigate across unrelated modules.

## 6. Responsive and mobile rules

Mobile is intentionally designed, not merely resized.

For every desktop interaction, decide its mobile transformation:

- inline action → contextual action;
- table → prioritized list/card or intentional horizontal surface;
- sidebar → sheet/navigation surface;
- modal → bottom sheet where appropriate;
- multi-column form → progressive sections;
- hover affordance → visible/touch affordance.

Critical actions must remain reachable with one hand where practical.

Respect safe areas, virtual keyboards and touch target requirements.

## 7. State design

Every feature must explicitly design meaningful states:

**loading · skeleton · first-use · populated · refreshing · processing · success · error · partial · offline/reconnecting · permission · not found · disabled · destructive confirmation · undo/recovery · searching · no results · filtered empty**

State changes must preserve context whenever safe.

## 8. Motion system

Motion communicates:

**direction · continuity · state · progress · cause and effect**

Use the smallest amount of motion that communicates the change.

### Baseline timing
- 100ms — immediate feedback
- 200ms — ordinary interaction
- 280ms — structural transition
- 360ms — emphasis

Prefer opacity, short translation, layout continuity, contextual expansion and progressive reveal.

Never use perpetual movement, ornamental particles, gratuitous bounce or animation that delays ordinary work.

All non-essential motion must respect `prefers-reduced-motion`.

## 9. Content and UX writing

Write for the business user, not the implementation.

Prefer:

- specific outcomes;
- clear next actions;
- human explanations;
- concise labels;
- recovery instructions.

Avoid:

- database terminology;
- internal IDs;
- raw provider errors;
- vague labels;
- AI clichés;
- unnecessary technical detail.

## 10. Accessibility

WCAG 2.2 AA is the baseline.

Design and implementation must account for:

- keyboard access;
- visible focus;
- semantic structure;
- labels;
- icon-only control names;
- contrast;
- status announcements;
- reduced motion;
- touch accessibility;
- screen readers;
- accessible data visualizations.

Accessibility failures in critical workflows are release blockers.

## 11. Data visualization

Charts must answer a business question.

Use:

**metric → context → change → implication → action**

Avoid charts that exist only to fill dashboard space.

Color must not be the only channel for meaning. Tooltips, labels, trends and accessible summaries should provide equivalent information where appropriate.

## 12. Attention and notifications

Notifications must earn attention.

Use interruption only when the information is actionable or important.

Prefer contextual feedback near the object/action over global notification noise.

## 13. Reference intelligence

External design references are used as research material.

Recommended research sources include:

- UI Skills / UI Skills Library — practical UI heuristics and component guidance;
- UI/UX Pro Max — searchable design-pattern and UX intelligence;
- Web Design Guidelines — web, responsive and accessibility checks;
- Product Design Guidelines — product flows, information architecture and usability;
- Interface Design Guidelines — interface hierarchy and interaction conventions;
- Dribbble — visual exploration only; never a usability authority;
- Mobbin — real product flows;
- Pageflows — end-to-end UX flows;
- Nielsen Norman Group — usability research;
- Material Design — system thinking;
- Apple Human Interface Guidelines — platform interaction;
- Radix UI — accessible primitives;
- shadcn/ui — composable implementation patterns;
- Motion — production motion;
- Typewolf — typography research;
- Godly, Awwwards and Land-book — visual references.

The rule is:

**principle → pattern → Avenize implementation**

Never:

**reference → copy**

## 14. Reference extraction

When a strong reference is encountered, extract its:

- hierarchy;
- spacing rhythm;
- typography relationships;
- surface treatment;
- interaction model;
- motion behavior;
- responsive transformation;
- content strategy.

Do not copy branding, proprietary visual identity or product-specific UI.

A design-reference extractor such as Design MD Chrome may be used to accelerate analysis, but extracted values must be normalized into Avenize tokens before implementation.

## 15. Design quality review

Before a UI change is considered complete, review it against:

### Clarity
- Is the purpose immediately clear?
- Is the next action obvious?
- Is context preserved?

### Hierarchy
- Can the user identify primary, secondary and supporting information?
- Is there unnecessary visual competition?

### Interaction
- Does every action communicate feedback?
- Can errors be recovered?
- Are destructive actions safely reversible where possible?

### Mobile
- Is the workflow intentionally designed for touch?
- Are important actions reachable?
- Does the hierarchy survive small screens?

### Accessibility
- Can the workflow be completed with keyboard and assistive technology?
- Is focus visible?
- Is motion reduced appropriately?

### Performance
- Does the interface respond immediately?
- Are loading states stable?
- Does motion or visual richness introduce avoidable cost?

### Taste
- Does the screen feel deliberate rather than generated?
- Is anything visually unnecessary?
- Does the screen belong unmistakably to Avenize?

## 16. Implementation discipline

Do not introduce a new design dependency solely to obtain an effect that existing Avenize primitives or browser capabilities can provide.

Do not create competing token systems.

Do not hard-code values when a canonical token exists.

Do not redesign a shared primitive locally inside a feature.

If a pattern is needed in three or more places, consider promoting it into the shared design system.

## 17. AI/design-agent operating rules

AI agents working on Avenize must:

1. Read the Avenize UX/UI Constitution before changing product UI.
2. Read this DESIGN.md before implementing a new UI pattern.
3. Reuse existing tokens and components.
4. Inspect nearby existing patterns before creating new ones.
5. Preserve product behavior while improving presentation.
6. Design all meaningful states.
7. Design mobile behavior explicitly.
8. Verify accessibility.
9. Verify the result in a real browser when possible.
10. Report evidence for visual/behavioral claims.
11. Prefer removal and simplification before addition.
12. Never introduce a reference site's visual language wholesale.

## 18. Definition of world-class

World-class Avenize is not the interface with the most effects.

It is the interface where:

- complexity is hidden;
- business relationships are obvious;
- actions are predictable;
- states are understandable;
- mobile feels native;
- motion communicates;
- accessibility is normal;
- performance remains fast;
- visual hierarchy feels intentional;
- the product is recognizable without being ornamental.

> **The sophistication belongs in the system. The simplicity belongs in the experience.**
