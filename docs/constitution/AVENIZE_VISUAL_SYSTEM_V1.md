# Avenize Visual System v1.0

Status: Active implementation layer
Purpose: operationalize the approved Avenize visual direction without replacing the existing UX constitution.

## Visual thesis
Avenize is editorial clarity + operational intelligence + human warmth.
The visual system is Typography + Color + Space + Shape + Surfaces + Iconography + Data + Imagery + Motion + Density + Localization + Accessibility.

## Typography
- **Fraunces Variable** is the editorial display face; **Inter Variable** is the product UI/body face; **JetBrains Mono Variable** is reserved for code and fixed-width data.
- Use the canonical eight-level type scale: Display 56px, H1 40px, H2 32px, H3 24px, H4 20px, Body 16px, Supporting 14px and Caption 12px (responsive clamps may reduce display sizes on narrow screens).
- Typography hierarchy is expressed through size, weight, line-height, tracking and measure; do not rely on size alone.
- All font files are bundled/self-hosted. Keep readable fallbacks and test numerals, NGN, long labels, dense tables, mobile sizes and supported scripts.
- One typographic hierarchy, multiple script implementations; never force one Latin font to cover every language.

## Color architecture
Use four semantic layers: Brand, Module, Semantic, Data.
Keep the product neutral-first. Saturated color is an accent, not the canvas.
Color must never be the only carrier of meaning.

## Spatial system
New design work follows an **8px base grid**: 8 / 16 / 24 / 32 / 40 / 48 / 56 / 64 / 96 / 128.
A 4px half-step is permitted only for optical alignment, compact control details and legacy compatibility; it is not a competing base scale.
Existing `--av-space-*` values remain stable while new work consumes `--av-grid-*` tokens.
Spacing is semantic: component internal space; related-object space; conceptual separation; narrative chapter space.
Proximity communicates business relationship.

## Density modes
- Explore: dashboard, onboarding, insights.
- Work: CRM, Projects, HR.
- Operate: Finance and dense tables.
- Focus: meetings, forms, quote creation and critical actions.
Mobile is not a smaller desktop layout; it is a focus-oriented composition.

## Surface hierarchy
Canvas → Group → Card → Floating → Modal.
Do not turn every object into a card. Elevation communicates hierarchy, not decoration or status. Glass is reserved for contextual, floating and selected marketing surfaces, with an opaque fallback and sufficient text contrast.
Layered glass is an opt-in focal treatment; ordinary cards and data surfaces remain opaque.

## Hero and ambient-light composition
- Full-bleed heroes are reserved for marketing storytelling and selected major overviews; they must not become the default layout for operational screens.
- Ambient light is subtle, static and subordinate to content, using approved forest/emerald and restrained gold tones.
- Hero typography follows the canonical type scale, and the primary action remains visually obvious.
- The composition must preserve mobile readability and must not create horizontal overflow.

## Card taxonomy
- Signal: what is happening?
- Action: what can I do?
- Relationship: how are business objects connected?
- Workspace: where do I work?
- Story: what should I understand or feel?
A card without a clear job should not be added.

## Shape language
- Soft: controls, buttons, tags.
- Confident: cards and panels.
- Structural: tables, large containers and page architecture.
Avoid applying the same large radius to everything.

## Iconography
Avenize icons are skeletal + structural + semantic + opinionated.
Rules: consistent stroke; consistent joins/caps; deliberate negative space; strong silhouette; monochrome by default; contextual color only for state; recognizable at 16px; optically adjusted at 16/20/24/32/48px; directionality survives RTL.
Lucide is the technical starting point. Product-facing icons must be accessed through the Avenize icon adapter so the underlying library can be normalized or replaced without touching product code.

## Business relationship language
Lead → Request → Quote → Accepted → Order → Revenue.
Employee → Attendance → Leave → Payroll.
Project → Task → Milestone → Delivery.
Relationships are first-class visual objects.

## Data visualization
Prefer Signal → Explanation → Context → Action.
A metric should explain what changed, why it matters and what the user can do next.

## Motion
Motion communicates Reveal → Connect → Respond → Progress → Celebrate.
Product motion is semantic. Marketing motion can be more expressive. Respect reduced motion.

## Accessibility and localization
WCAG 2.2 AA baseline. Color never carries meaning alone. Focus states remain visible. Text may expand without breaking composition. RTL preserves meaning and hierarchy. Currency, date and number formatting are locale-aware.

## Implementation law
Feature code consumes Avenize tokens, Avenize primitives, the Avenize icon adapter and canonical motion values. Do not import arbitrary icon sets or invent visual tokens inside feature code.

## Current implementation coverage
- Foundation tokens and visual primitives: active.
- Avenize icon adapter: active across migrated core primitives and state/feedback surfaces.
- Card taxonomy: active across Dashboard, CRM, Leads, Meetings, Requests, Requisitions, Quotes, Sales Orders, Projects, Finance and HR surfaces.
- Business relationship flow: active on the Dashboard commercial journey.
- Finance Center visual-card migration: complete through the current closeout pass.
- Fraunces, Inter and JetBrains Mono: bundled and loaded in the runtime; rendered multilingual QA remains part of final visual certification.
- California: intentionally not activated until the exact family/foundry and license are verified.

## Migration order
1. Foundations and tokens.
2. Icon adapter.
3. Core controls.
4. Card taxonomy.
5. Dashboard/home.
6. Business-object relationships.
7. Module surfaces.
8. Marketing storytelling.
9. Mobile-specific compositions.
10. Localization and RTL visual QA.

This order is deliberate: it prevents a broad visual rewrite from creating inconsistent intermediate states.