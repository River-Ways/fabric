# Avenize Design Skill Capability Matrix

Review date: 2026-10-03
Scope: current web + mobile product design system and implementation governance.

External skills are used as lenses, not as competing design systems. AVENIZE-BRAND-CONSTITUTION.md v4.0 is the identity authority; AVENIZE-DESIGN-CONSTITUTION.md governs product UX/UI. Skills must preserve the text-first wordmark, current tagline, forest/parchment palette and approved typography roles.

| Skill | Capability expected | Current Avenize coverage | Gap found | Implementation |
|---|---|---|---|---|
| Impeccable | critique, audit, polish, harden, responsive review, anti-pattern detection | Covered: design constitution, redesign closeout, visual QA, legacy sweep | No single gate proved all seven lenses together | Added design-skill-stack gate and matrix; legacy-zero rule is explicit |
| UI/UX Pro Max | searchable design intelligence across UX, type, color, responsive, a11y, motion, charts | Partial: strong local tokens, UX constitution, responsive/a11y rules | No machine-readable capability contract for the intelligence layer | Added reference-family contract and normalization workflow |
| Emil Kowalski | interaction quality, timing/easing, purposeful motion, reduced motion | Partial: GSAP + Lenis + motion tokens + reduced-motion | PremiumMotion manually attached listeners without cleanup | Fixed listener cleanup; motion remains token-driven and reduced-motion aware |
| shadcn/ui | project-aware component composition, semantic tokens, variants, existing-component-first | Partial/strong: components.json, canonical UI directory, registry, shared primitives | No dedicated gate checked project configuration + canonical primitive ownership | Added enforcement gate; Avenize remains the visual authority |
| interaction-design | affordances, states, feedback, recovery, keyboard/touch behavior | Strong: AvenizeState has 12 states; focus/focus-trap patterns; taskbar and command surfaces | Mobile login had weak semantic/accessibility metadata | Strengthened login labels, alert semantics and disabled state |
| interface-design | hierarchy, density, layout, relationship visibility, component consistency | Strong: visual system, relationship flow, density tokens, card primitives | Mobile authentication still used a stale brand mark | Replaced the retired letter mark with the then-current native AvenizeMark primitive; this does not certify that legacy artwork as the current secondary A-mark. The v4 supplied artwork audit is tracked separately. |
| web-design-guidelines | semantic HTML, accessibility, responsive behavior, focus, touch, reduced motion | Partial/strong: axe dependency, UX tests, focus styles, reduced-motion CSS | No consolidated design-skill gate and evidence contract | Added consolidated gate + explicit evidence requirements |

## Implementation status

### Now enforced
- One Avenize design authority.
- Seven named review lenses.
- Existing-token/component-first normalization.
- Legacy-zero requirement.
- Mobile-first requirement.
- Reduced-motion requirement.
- Browser verification requirement.
- Accessibility and interaction-state requirements.
- Evidence requirement for closeout.

### Concrete fixes made in this pass
1. Removed the stale single-letter mobile login mark.
2. Added the canonical native mobile Avenize mark.
3. Added accessibility labels/roles/state metadata to mobile login controls.
4. Fixed PremiumMotion event-listener cleanup to prevent accumulation across route changes.
5. Added the seven-lens capability matrix.
6. Added a machine-checkable enforcement gate.

## What is deliberately not copied

Avenize does not import another product's brand, color system, typography system, component identity, or exact compositions. External references supply principles and review heuristics only.

## Closeout sequence

Discover -> map capability -> apply Avenize constitution -> implement -> interaction/a11y review -> motion review -> legacy sweep -> browser verification -> production evidence.
