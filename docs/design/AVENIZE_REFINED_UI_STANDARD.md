# Avenize Refined UI Standard

Status: **production standard**

## Purpose

Avenize uses the strongest parts of the previous Saturday interface direction together with the newer shadcn/ui approach. The result is one standard, not two competing visual systems.

## The standard

### 1. Information hierarchy

- Decision-first: users see what matters now before secondary detail.
- Clear page title, short contextual explanation, current state, then actions/evidence.
- Preserve the Saturday direction's calm hierarchy and business-oriented language.
- Never fabricate activity, metrics, recommendations, or progress to make a screen look populated.

### 2. Component architecture

- shadcn-style components in `src/components/ui` are the source of truth for reusable interface primitives.
- Prefer `Card`, `Button`, `Badge`, `Tabs`, `Dialog`, `Sheet`, `DropdownMenu`, `Popover`, `Select`, `Input`, `Label`, `Checkbox`, `Switch`, `Progress`, `Alert`, `Table`, `Skeleton`, and `Separator` before bespoke equivalents.
- Product components compose these primitives rather than recreating their interaction behavior.
- Avenize tokens provide brand identity; component structure remains consistent.

### 3. Visual language

- Clean surfaces, restrained borders, readable hierarchy, compact but breathable spacing.
- Avenize brand tokens control color; no arbitrary product colors.
- Rounded corners are consistent within a surface hierarchy; avoid decorative excess.
- Shadows communicate elevation only where useful.
- Icons support meaning and navigation; they do not replace labels where labels are necessary.

### 4. Interaction

- Keyboard and pointer interactions must behave consistently.
- Focus-visible states are mandatory.
- Dialogs and sheets must trap/restore focus correctly and close predictably.
- Touch controls must be comfortable on mobile.
- Links navigate; buttons perform actions. Do not nest interactive elements.
- Avoid decorative animation. Respect reduced-motion preferences. State changes should remain understandable without motion.

### 5. Responsive behavior

- Mobile is a first-class layout, not a compressed desktop layout.
- Context/navigation controls may scroll horizontally when necessary.
- Dense desktop grids stack into readable mobile sections.
- Text may truncate only where the full value remains accessible through an appropriate interaction.

### 6. Truthful states

Every data surface distinguishes:

- loading
- available
- empty
- unavailable/error

An unavailable signal is never rendered as a successful zero. Empty business data is not replaced with demo content.

## Migration rule

When an existing screen has bespoke interaction markup and a matching Avenize shadcn primitive exists, migrate the interaction to the primitive without changing the underlying business behavior.

The goal is not to redesign every screen at once. The goal is to eliminate visual and interaction drift while preserving production functionality.

## Release gate

A UI change is complete only when:

1. The intended interface is implemented in source.
2. Obsolete logo/loading/animation behavior is removed where superseded.
3. Reusable interactions use the shared shadcn-compatible primitives.
4. TypeScript, lint, tests, and production build pass.
5. The deployment is READY.
6. The canonical production application serves the new build.

This standard supersedes ad-hoc Saturday-only and pre-shadcn UI fixes.