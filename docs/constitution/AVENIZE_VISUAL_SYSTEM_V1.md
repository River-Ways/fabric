# Avenize Visual System v1.0

Status: Active implementation layer
Purpose: operationalize the approved Avenize visual direction without replacing the existing UX constitution.

## Visual thesis
Avenize is editorial clarity + operational intelligence + human warmth.
The visual system is Typography + Color + Space + Shape + Surfaces + Iconography + Data + Imagery + Motion + Density + Localization + Accessibility.

## Typography
- The canonical brand typography roles are editorial display (Fraunces or Newsreader), interface/body (Plus Jakarta Sans or Inter), and technical/data (JetBrains Mono, used sparingly).
- Every role must include robust system fallbacks; semantic role tokens are the only approved runtime interface.
- Font-family declarations do not prove that font files are installed or loaded. Until approved self-hosted assets are bundled and runtime-verified, the system fallback is the actual rendered typeface.
- Before activating self-hosted assets, verify licensing, bundle size, numerals, currency symbols, long labels, dense tables, mobile sizes, dark mode, RTL and supported scripts.
- One typographic hierarchy, multiple script implementations; never force one Latin font to cover every language.

## Color architecture
Use four semantic layers: Brand, Module, Semantic, Data.
Keep the product neutral-first. Saturated color is an accent, not the canvas.
Color must never be the only carrier of meaning.

## Spatial system
Canonical spacing follows a 4px base: 4 / 8 / 12 / 16 / 24 / 32 / 48 / 64 / 96 / 128.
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
Do not turn every object into a card. Elevation communicates hierarchy, not decoration or status. Glass is reserved for contextual, floating and selected marketing surfaces.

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
- Approved typography role stacks are declared in the canonical brand layer; Fraunces, Newsreader, Plus Jakarta Sans, Inter and JetBrains Mono font assets are not yet confirmed bundled or runtime-loaded.
- Any prior Hanken/Geist/California direction is superseded by brand constitution v4.0.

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