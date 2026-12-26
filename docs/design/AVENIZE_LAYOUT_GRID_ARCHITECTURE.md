# Avenize Layout & Grid Architecture

**Status:** Governing implementation contract for responsive composition  
**Effective:** 2026-12-26  
**Authority:** Subordinate to the Avenize UX/UI and brand constitutions; extends the existing token/component system.

## Purpose

Avenize layouts adapt to the user's task, available space, content relationships and device—not merely shrink a desktop composition. The grid serves the task; the task never serves the grid.

## 1. Responsive grid foundations

Use these composition guides:

- **Wide desktop:** 12 columns.
- **Tablet / compact desktop:** 8 columns.
- **Mobile:** 4 columns.

These are not a requirement that every page display visible columns. Use existing Avenize spacing, typography, surface and container tokens. Never introduce a competing token system.

Every layout must define its content container, maximum readable width, gutter behavior, primary and supporting regions, and the point where its information hierarchy changes.

## 2. Approved composition patterns

| Pattern | Use when | Guardrail |
|---|---|---|
| Modular grid | Repeated business objects or comparable metrics | Keep identity and status consistent |
| Baseline rhythm | Text-heavy settings, reports and forms | Align typography and vertical spacing to existing tokens |
| Bento composition | Executive overview with genuinely different priorities | Every panel must support a decision; no decorative card accumulation |
| Fluid grid | Variable-width content and responsive workspaces | Define min/max behavior and prevent overflow |
| Editorial/asymmetric | Marketing storytelling or focused explanation | Preserve reading order and task completion |
| Data-table layout | Dense operational records | Preserve sorting, filtering, selection and mobile access |

## 3. Container-first responsiveness

Prefer container queries when a component's composition depends on the space allocated to it, rather than the whole viewport.

- Components must remain usable in narrow side panels, split panes and dialogs.
- Viewport media queries remain appropriate for page-level navigation and shell transformations.
- Avoid breakpoint-only CSS that assumes a component always occupies the full viewport.
- Fluid type and spacing must use bounded values and documented Avenize tokens.

## 4. Reflow, zoom and minimum dimensions

Meet WCAG 2.2 AA reflow expectations:

- At 320 CSS px width, ordinary content reflows without two-dimensional page scrolling.
- Inherently two-dimensional content may use a clearly bounded, intentionally scrollable region with every control reachable.
- At 200% zoom, content and actions remain available without clipping or overlap.
- At 400% zoom / 320 CSS px equivalent, preserve reading order and task completion.
- Do not impose fixed heights on content-bearing regions.
- Long labels, translated copy, validation messages and user-generated content wrap safely.
- Sticky elements must not obscure focus, validation or primary content.

## 5. Task-adaptive composition

Choose layout by the user's job, not a universal dashboard template.

| Surface | Primary layout concern |
|---|---|
| Finance | Numeric comparison, period context, reconciliation and readable totals |
| CRM | Fast scanning, ownership, customer relationship and next action |
| Projects | Dependencies, timeline, ownership and cross-work relationships |
| Inventory | Dense records, status, quantity and fast operational actions |
| People / HR | Identity, permissions, relationship and sensitive-data boundaries |
| Executive home | Orientation → attention → understanding → action |

The same data may use a different composition on mobile, but identity, status, relationships and primary action remain understandable.

## 6. Content and state resilience

Check short and long titles, missing optional fields, large and small record counts, empty and filtered-empty states, loading and partial states, error and permission states, long localized text, large numeric values, keyboard focus and open overlays.

Do not solve overflow by hiding important information or shrinking text below readable sizes.

## 7. Visual Design Critic

For every substantial layout review, assess:

1. Alignment: column edges, baselines, gutters and shared anchors.
2. Container logic: readable width, nested containers and component constraints.
3. Rhythm: consistent spacing and typography cadence.
4. Responsive transformation: 12/8/4 behavior and intentional structural changes.
5. Nested grids: no accidental competing column systems.
6. Density: content priority and task fit, not whitespace quantity alone.
7. Reflow: 320px, 200% zoom, long content and localization.
8. Overflow: clipped content, horizontal page scroll and unreachable controls.
9. State resilience: empty/loading/error/permission/populated variants.
10. Complexity: remove layout layers that do not improve comprehension or action.

Every finding identifies the surface, observed evidence, user impact, correction and verification method. Aesthetic preference alone is not a defect.

## 8. Implementation contract

Before changing a surface:

1. Inspect its shell, tokens, primitives and neighboring compositions.
2. Record the user task and content hierarchy.
3. Select the smallest suitable grid pattern.
4. Reuse existing components and semantic tokens.
5. Add a shared primitive only when behavior is reusable.
6. Preserve business behavior and data permissions.
7. Test desktop, tablet, mobile, zoom, keyboard and meaningful states.
8. Remove superseded layout rules on the affected surface.

## 9. Acceptance criteria

A layout change is not closed until the intended task is clearer; hierarchy survives 12/8/4 composition changes; no unintended page-level horizontal overflow exists; 320px reflow and 200% zoom are usable; keyboard focus and primary actions remain reachable; long content and empty/error/loading states are handled; Avenize tokens remain authoritative; and real browser evidence is recorded.
