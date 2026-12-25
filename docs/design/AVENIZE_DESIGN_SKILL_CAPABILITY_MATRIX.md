# Avenize Design Skill Capability Matrix

Review date: 2026-12-25
Scope: current web + mobile product design system and implementation governance.

External skills are used as lenses, not as competing design systems. Avenize constitutions remain authoritative.

| Skill | Capability expected | Current Avenize coverage | Gap found | Implementation |
|---|---|---|---|---|
| Impeccable | critique, audit, polish, harden, responsive review, anti-pattern detection | Covered: design constitution, redesign closeout, visual QA, legacy sweep | No single gate proved all seven lenses together | Added design-skill-stack gate and matrix; legacy-zero rule is explicit |
| UI/UX Pro Max | searchable design intelligence across UX, type, color, responsive, a11y, motion, charts | Partial: strong local tokens, UX constitution, responsive/a11y rules | No machine-readable capability contract for the intelligence layer | Added reference-family contract and normalization workflow |
| Emil Kowalski | interaction quality, timing/easing, purposeful motion, reduced motion | Partial: GSAP + Lenis + motion tokens + reduced-motion | PremiumMotion manually attached listeners without cleanup | Fixed listener cleanup; motion remains token-driven and reduced-motion aware |
| shadcn/ui | project-aware component composition, semantic tokens, variants, existing-component-first | Partial/strong: components.json, canonical UI directory, registry, shared primitives | No dedicated gate checked project configuration + canonical primitive ownership | Added enforcement gate; Avenize remains the visual authority |
| interaction-design | affordances, states, feedback, recovery, keyboard/touch behavior | Strong: AvenizeState has 12 states; focus/focus-trap patterns; taskbar and command surfaces | Mobile login had weak semantic/accessibility metadata | Strengthened login labels, alert semantics and disabled state |
| interface-design | hierarchy, density, layout, relationship visibility, component consistency | Strong: visual system, relationship flow, density tokens, card primitives | Public and authentication surfaces still mixed uppercase wordmarks, standalone icons and duplicate labels | Replaced icon/uppercase lockups with the lowercase text-only `avenize` wordmark across web and static marketing surfaces; updated PWA wordmark assets and mobile asset generator |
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
1. Replaced standalone and single-letter brand marks with the lowercase text-only wordmark.
2. Updated SVG/PWA wordmark assets and the mobile asset generator.
3. Added accessibility labels/roles/state metadata to mobile login controls.
4. Fixed PremiumMotion event-listener cleanup to prevent accumulation across route changes.
5. Added the seven-lens capability matrix.
6. Added a machine-checkable enforcement gate.

## What is deliberately not copied

Avenize does not import another product's brand, color system, typography system, component identity, or exact compositions. External references supply principles and review heuristics only.

## Closeout sequence

Discover -> map capability -> apply Avenize constitution -> implement -> interaction/a11y review -> motion review -> legacy sweep -> browser verification -> production evidence.
