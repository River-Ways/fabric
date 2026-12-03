# Avenize Design Reference Registry

Active implementation reference. Subordinate to the Avenize constitutions and DESIGN.md.

| Reference | Use it for | Never use it as |
|---|---|---|
| UI Skills / UI Skills Library | UI heuristics and component checks | Avenize brand authority |
| UI/UX Pro Max | Design-pattern, style, typography, UX and visual exploration | Avenize tokens or identity |
| Web Design Guidelines | Accessibility, responsive and interaction quality | Business rules |
| Product Design Guidelines | Flows, IA and usability reasoning | Avenize visual identity |
| Interface Design Guidelines | Controls, hierarchy and interaction conventions | Brand authority |
| Dribbble | Visual inspiration and competitive exploration | Usability/accessibility proof |
| GetLayers | Selective composition, depth, restrained motion and layered visual concepts | Avenize's layout or identity copied wholesale |
| Textura Agency | Art direction, spatial storytelling and interaction craftsmanship | Decorative complexity that weakens usability |

## Normalization
**Reference → principle → Avenize pattern → shared component/token → browser verification**

Never **reference → copy**.

## Review dimensions
Hierarchy, clarity, next action, information density, business-object relationships, responsive/mobile transformation, keyboard/screen-reader behavior, contrast, touch targets, loading/error/empty/recovery states, motion purpose, reduced-motion behavior, performance, legacy UI leakage, and Avenize brand continuity.

## Avenize anchors
- AVENIZE-DESIGN-CONSTITUTION.md
- AVENIZE-BRAND-CONSTITUTION.md
- Avenize-Brand-Guidelines.md
- DESIGN.md
- src/styles/avenize-design-constitution.css
- .agents/skills/redesign-skill/SKILL.md
- .agents/skills/taste-skill/SKILL.md

## Anti-regression
A new design direction is incomplete while obsolete Avenize visual language remains on the affected surface.

## Additional UI and motion references (2026-11-28)

These references were added as candidate inputs for the Experience Acceleration → Ads Gate programme. They do not override the brand or UX constitutions. See [the execution contract](../operations/AVENIZE_EXPERIENCE_ACCELERATION_ADS_GATE_2026-11-28.md) for prioritization, release boundaries and the source/license evidence requirements.

| Reference | Use it for | Adoption boundary |
|---|---|---|
| [Scrolltide](https://scrolltide.co/) | Scroll/3D interaction patterns and component ideas | Inspiration; do not import wholesale |
| [Scroll Shaders](https://scrollshaders.com/) | Shader visual experiments | Post-launch or opt-in; measure GPU/mobile cost |
| [Footer Design](https://footer.design/) | Marketing footer patterns | Preserve Avenize information architecture |
| [CTA Gallery](https://cta.gallery/) | Conversion and CTA patterns | Preserve consent, event and destination contracts |
| [Refero Styles](https://styles.refero.design/) | Real-product visual references | Extract principles, not copied brand identity |
| [Vanta UI](https://www.vantaui.com/explore) | Background effects and visual treatments | Use sparingly; no decorative effects that obscure content |
| [Remotion](https://github.com/remotion-dev/remotion) | Programmatic video and motion assets | Authoring workflow, not default UI runtime |
| [Motion Canvas](https://github.com/motion-canvas/motion-canvas) | Animation/video authoring | Keep outside core app bundle |
| [Motion](https://github.com/motiondivision/motion) | React motion patterns | Compare with existing GSAP before adoption |
| [Ola](https://github.com/franciscop/ola) | Lightweight value interpolation | Verify license, maintenance and need |
| [Manim Community](https://github.com/ManimCommunity/manim) | Mathematical/technical animation | Content production, not routine UI motion |
| [Shifty](https://github.com/jeremyckahn/shifty) | Tweening | Compare against existing animation stack |
| [Two.js](https://github.com/jonobr1/two.js) | 2D vector graphics | Feature-specific only |
| [Lottie Web](https://github.com/airbnb/lottie-web) | Lottie playback | Validate asset size and reduced-motion fallback |
| [TweenJS](https://github.com/CreateJS/TweenJS) | Tweening | Avoid adding a competing engine without proof |
| [Lume](https://github.com/lume/lume) | Declarative 3D/web graphics | Separate experiment; assess browser and bundle support |
| [gifenc](https://github.com/mattdesl/gifenc) | GIF encoding | Build tooling only unless a product requirement exists |
| [Konva](https://github.com/konvajs/konva) | Interactive 2D canvas | Use only for canvas-native product workflows |
| [Blender](https://github.com/blender/blender) | 3D asset authoring | Offline asset pipeline |
| [Three.js](https://github.com/mrdoob/three.js) | 3D web graphics | Not a default dependency; defer from Ads Gate path |
| [Godot](https://github.com/godotengine/godot) | Interactive/game engine | Separate application/desktop experiments |
| [Babylon.js](https://github.com/BabylonJS/Babylon.js) | 3D web graphics | Evaluate against Three.js; do not adopt both by default |
| [Proton](https://github.com/drawcall/Proton) | Particle effects | Only when it communicates meaning and meets performance budgets |

The original post had truncated GitHub links for Julian Garnier's project and some repository paths. Do not infer those identities; resolve the exact URLs before adding them to the adopted-source inventory.

### Existing dependency preference

The current package manifest already includes GSAP, Lenis and Hanken Grotesk Variable. Prefer the existing stack and tokens. Any new dependency requires a concrete use case, current license/maintenance review, bundle-size assessment, accessibility/reduced-motion plan and approval.