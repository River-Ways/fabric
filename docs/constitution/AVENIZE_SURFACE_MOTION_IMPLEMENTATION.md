# Avenize Surface, Overlay, Taskbar & Motion Implementation Contract

## Status

**Implemented in the shared UI layer.**

This contract turns the Avenize UI/UX Constitution into reusable code primitives.

## Canonical implementation

- `src/styles/avenize-surfaces.css` — surface, elevation, layering, taskbar and motion tokens.
- `src/components/ui/avenize-primitives.tsx` — canonical React primitives.
- `src/components/ui/index.ts` — public UI primitive exports.
- `src/styles/avenize-brand.css` — imports the surface/motion layer so existing application entrypoints receive it automatically.

## Canonical primitives

- `AvenizeCard`
- `AvenizeCardHeader`
- `AvenizeCardContent`
- `AvenizeCardFooter`
- `AvenizeOverlay`
- `AvenizeTaskbar`
- `AvenizeMotion`

## Constitutional rules

### Cards

Use the canonical card primitive for reusable card surfaces. Interactive cards expose keyboard activation, focus, selected and disabled states. Card variants are limited to `flat`, `elevated`, `featured` and `interactive`.

### Overlays

Use the lowest interruption level that can complete the task. Supported kinds are `popover`, `menu`, `panel`, `sheet` and `modal`. Layering is semantic and centralized; arbitrary page-level z-index values are prohibited.

### Taskbar

The taskbar is an action layer, not a duplicate navigation system. It supports resting, contextual, focus and command states and has a responsive mobile mode.

### Motion

Motion is limited to a controlled duration/easing vocabulary and automatically respects `prefers-reduced-motion`.

### Accessibility

Interactive cards expose keyboard activation and visible focus. Taskbar actions are real buttons. Overlays close on Escape by default and move focus into the surface when opened.

## Reference principles

Avenize uses proven SaaS/product interaction principles from Linear, Notion, Vercel/Geist, Raycast, Apple HIG and accessible primitive systems. These are reference inputs, not visual clones. Avenize's business workflow remains the source of truth.

## Migration rule

New feature work must consume these primitives instead of creating page-local card, overlay, taskbar or motion systems. Existing legacy patterns are migrated opportunistically and must not be expanded.
