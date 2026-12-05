# Avenize responsive layout grid system

## Purpose

Avenize uses one shared responsive layout contract across authenticated workspaces and public product surfaces. The grid controls composition and spacing only; it must never grant access to modules, records or actions.

## Grid model

| Viewport | Columns | Typical use |
|---|---:|---|
| Wide desktop (1200px and above) | 12 | Executive dashboards, analytics, operational workspaces |
| Tablet and compact desktop (768–1199px) | 8 | Split workspaces, medium data panels, compact dashboards |
| Phone (up to 767px) | 4 | Mobile-first task completion, compact metrics, stacked records |

The content frame is capped at 1440px by default. Page gutters and grid gaps are fluid CSS tokens and reduce on narrow phones.

## Shared primitives

- `.av-page-container`: centred, width-capped page frame; authenticated Shell routes receive gutters from the Shell content frame.
- `.av-page-container--guttered`: adds responsive gutters for standalone/public surfaces outside the Shell.
- `.av-readable-container`: readable text measure.
- `.av-page-section`: consistent vertical section rhythm.
- `.av-layout-grid`: explicit column grid.
- `.av-dashboard-grid`: dashboard composition grid.
- `.av-layout-grid--auto`: content-first responsive card grid.
- `.av-layout-grid--metrics`: metric cards that fit the available width.
- `.av-layout-grid--compact`: compact launcher / shortcut grid.
- `.av-layout-container`: named inline-size container for component-level adaptation.
- `.av-grid-table-region` and `.av-grid-chart-region`: safe boundaries for wide data visualisations.

Use `.av-grid-span-1` through `.av-grid-span-12` for desktop spans, `.av-grid-span-tablet-1` through `.av-grid-span-tablet-8` for tablet overrides, and `.av-grid-span-mobile-1` through `.av-grid-span-mobile-4` for phone overrides.

Existing `.av-editorial-bento` and `.av-editorial-span-*` classes remain supported and now map to the same 12 / 8 / 4 responsive model.

## Layout rules

1. Use CSS Grid for page composition and aligned dashboard panels; use Flexbox for one-dimensional alignment within components.
2. Use `minmax(0, 1fr)` and `min-width: 0` to prevent long content from forcing grid overflow.
3. Prefer auto-fit grids for card collections whose count changes with available width.
4. Use container queries when a component's own width matters more than the viewport width.
5. Keep data tables and charts inside explicit horizontal overflow regions on narrow screens.
6. Do not globally flatten every grid to one column. Mobile layouts may use all four columns when the content remains readable.
7. Do not use grid position to imply permission, importance, or workflow status.
8. Keep touch targets, keyboard focus, reduced-motion behaviour and semantic DOM order intact.

## Adoption sequence

- Initial adoption: executive command centre, CRM, finance, cash flow, inventory, projects and reports now use the shared page frame; KPI groups use content-first responsive metric grids.
- Next: apply the same primitives to service operations, tickets, meeting intelligence and remaining role-specific workspaces.
- Then: migrate remaining legacy page layouts in small, visually verified slices.
- For each migrated page, verify desktop, tablet, narrow phone and large-text / zoom layouts before closing the work.

## Verification

The layout-grid contract test checks that the stylesheet is imported by the canonical entrypoint, defines the 12 / 8 / 4 breakpoints, exposes responsive span utilities and includes container-query and overflow-safe primitives. Browser screenshots and keyboard checks are still required for each migrated screen; a static contract test is not visual certification.
