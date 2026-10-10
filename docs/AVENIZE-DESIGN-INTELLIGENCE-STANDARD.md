# Avenize Design Intelligence Standard

This standard incorporates useful principles from Mobbin, Kombai and design engineering into the existing Avenize motion/glass system without copying third-party UI.

## Reference roles

### VibeUI.online — layout-pattern discovery
Use VibeUI to explore alternative structures for hero sections, navigation, pricing, dashboards, onboarding, testimonials and footers. Treat prompts as starting points for critique and adaptation, not as production-ready specifications. Reuse existing Avenize primitives and verify the implementation in a browser; do not add dependencies solely to reproduce a reference.

### GetLayer and Textura — website/art-direction references
Use these as visual and interaction references for agency and marketing-site work. Select only patterns that suit the intended audience and brand position. Keep the River Ways agency-site identity distinct from River Ways' corporate identity, and keep Avenize's product identity independently recognizable.

### Mobbin — real-world product patterns
Use Mobbin as a research reference for mobile-first navigation and information architecture, onboarding, checkout, settings, search, profile and account flows, bottom sheets, dialogs, tabs, toasts, progressive disclosure and complete user journeys.

Avenize rule: borrow the interaction principle, then express it through Avenize tokens, components and business language.

### Kombai — design-to-production discipline
Use the Kombai model of working from existing repository context: reuse Avenize components, tokens, hooks and patterns before creating new ones; keep design and implementation connected; test responsive states in a real browser; refine against actual rendered output; use plans for cross-cutting UI changes; preserve accessibility and stack conventions.

Avenize rule: no generated visual treatment becomes production until it fits the existing design system and passes browser verification.

### Design Engineering — design and code as one discipline
Every important visual decision has an implementation token or component. Interaction states are designed: default, hover, focus, pressed, disabled, loading, success and error where applicable. Responsive behavior is explicit. Accessibility is part of the component API. Motion, typography, spacing and color are reusable primitives. Visual quality is checked in the browser at real breakpoints.

## Avenize implementation rules

1. Research → pattern → Avenize component → browser verification.
2. Never copy a third-party screen verbatim.
3. Prefer existing Avenize primitives over new one-off CSS.
4. Use motion to communicate hierarchy, continuity or feedback.
5. Use glass selectively for hierarchy; never make the entire application translucent.
6. Preserve touch targets and keyboard/focus behavior.
7. Every new interaction must respect prefers-reduced-motion.
8. Mobile behavior is designed at the same time as desktop behavior.
9. Visual changes must be checked against real production-like data, not only placeholder content.
10. A component is not complete until its visual, responsive, accessibility and interaction states are covered.

## Required state matrix

For interactive components, consider:

default → hover → focus-visible → pressed → disabled → loading → success/error

Not every component needs every state, but omission must be intentional.

## Reference stack

Mobbin informs what real products do.
Kombai informs how design context becomes production code.
Design engineering informs how design and implementation stay one system.
WithAnimation informs motion craft.
SSGOI informs spatial continuity.
Iconly informs icon consistency.
Liquid Glass informs selective material treatment.

Avenize remains the final design authority.
