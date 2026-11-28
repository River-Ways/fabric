# Avenize Open-Source UI Adaptation Plan

Status: implementation brief / source intake; no third-party UI code copied yet.
Target repository: `akinsify00511-cpu/fabric`
Branch: `feat/open-source-design-adaptation`

## Objective

Improve the consistency and visual quality of Avenize by adapting selected open-source styles and components to the existing application. This is not a template replacement. Preserve Avenize's React + Vite architecture, Supabase integrations, authorization, payments, route behavior, internationalization, and Cloudflare Worker deployment.

## Governing product rules

Follow `AVENIZE-BRAND-CONSTITUTION.md` and `AVENIZE-DESIGN-CONSTITUTION.md`. `AVENIZE-DESIGN-SPECIFICATION.md` is historical and superseded for current identity tokens.

- Make complexity invisible: human, calm, clear, capable, thoughtful, premium.
- The user should understand where they are, what matters now, and what they can do next.
- Keep the homepage an orientation space, not a KPI wall.
- Keep interfaces accessible, responsive, fast, and plain-language.
- Do not add decorative motion that slows business tasks or causes reduced-motion/accessibility problems.
- Do not weaken authentication, role checks, RLS, validation, or data contracts to accommodate UI components.

## Source candidates

1. **shadcn/ui** — https://github.com/shadcn-ui/ui  
   Use as a source for individual accessible primitives and composable patterns, only after checking the existing component stack and aliases.
2. **Shadcn Dashboard (React + Vite)** — https://github.com/shadcndashboard/shadcndashboard  
   Inspect its CSS, shell/navigation, form, table, and authentication presentation patterns. Its current stack includes React, Vite, Tailwind CSS v4, Base UI, and other dependencies; do not import its app shell or dependency graph wholesale. Its README requests attribution; verify the current LICENSE and attribution instructions before reuse.
3. **dashboardcn** — https://dashboardcn.com/docs  
   Candidate source for KPI cards, charts, funnels, ranked lists, and data tables. The documentation says components are copied into the app and MIT-licensed. Check component dependencies and compatibility before adoption.
4. **Motion Primitives** — https://github.com/ibelick/motion-primitives  
   Candidate source for a small number of purposeful motion patterns. Verify the current license, peer dependencies, accessibility, and reduced-motion behavior before reuse.
5. **GSAP** — https://gsap.com/  
   Already present in Avenize's package manifest. Prefer existing dependencies and only use GSAP for intentional marketing-page or guided-flow animation where it materially improves understanding.

## Existing Avenize styling surfaces to inspect first

- `src/index.css`
- `src/styles/`
- Shared components under `src/components/`
- Existing design tokens and the design/constitution validation scripts
- `package.json` and lockfile
- `scripts/check_ui_constitution.py`, `scripts/design-constitution-sweep.mjs`, and relevant UI contract tests

Do not assume a new framework is needed. Inventory existing CSS, token ownership, Tailwind configuration, component primitives, and duplicate/overriding styles before proposing changes.

## Implementation sequence

### Phase 1 — Inventory and reference comparison
- Map global styles, theme variables, shared UI primitives, layout shells, public marketing pages, onboarding, and representative app modules.
- Identify conflicting tokens, duplicated styles, inconsistent component variants, and any current style ownership/registry rules.
- Compare source candidates against existing Avenize patterns and list only specific components/files worth adapting.
- Produce a source ledger with repository URL, exact file path, commit/ref, license, attribution, dependencies, intended Avenize destination, and verification status.

### Phase 2 — Foundation before page redesign
- Define/align tokens within the existing canonical token system; do not introduce a parallel theme.
- Standardize typography, spacing, surface hierarchy, borders, focus rings, button variants, form controls, cards, tables, dialogs, empty/loading/error states, and responsive behavior.
- Keep the existing brand constitution authoritative.
- Do not globally change CSS until token ownership and cascade/import order are understood.

### Phase 3 — Pilot implementation
- Select one low-risk, representative surface first (shared button/form/card or one reporting component).
- Adapt the source into Avenize's current patterns; do not paste a whole dashboard template.
- Preserve all existing event handlers, form semantics, data bindings, permission checks, and persistence.
- Avoid new paid dependencies and avoid dependency additions unless clearly justified.

### Phase 4 — Expand in priority order
1. Public homepage and shared marketing-page sections.
2. Signup/signin and role-aware onboarding.
3. Shared application shell, navigation, page headers, forms, and dialogs.
4. CRM, Projects, Finance, HR, reporting and organization-admin surfaces.
5. Mobile/tablet refinements and purposeful motion.

Every role must land on a relevant workspace/home surface, with visibility and actions determined by actual permissions, not visual role selection alone.

### Phase 5 — Verification and release
- Run the existing typecheck, lint, unit tests, UI contract tests, design constitution checks, and relevant UX/E2E tests.
- Add/update visual or interaction coverage for changed surfaces where the repo's test setup supports it.
- Check keyboard navigation, visible focus, contrast, reduced motion, responsive layouts, empty/loading/error states, and no horizontal overflow.
- Confirm no regressions to Supabase persistence, authentication, organization boundaries, payments, locale/currency behavior, or route/deep-link behavior.
- Verify the Cloudflare build and deployment path; do not use Vercel as the production lane.
- Do not merge or claim production completion until the actual checks and rendered pages support it.

## Acceptance criteria

- No full-template replacement and no unreviewed bulk CSS imports.
- No unauthorized changes to business logic, data access, security, or deployment.
- Every third-party copied/adapted source has recorded license and attribution review.
- Avenize has one coherent token/component system rather than competing visual systems.
- Changes improve actual rendered pages, not just documentation or a design report.
- Typecheck, lint, relevant tests, and existing design/contract gates pass; any blocker is explicitly reported.

## Current status

- Repository access confirmed; default branch is `main`.
- Existing stack confirmed from `package.json`: React 19, Vite, Tailwind CSS Vite plugin, Supabase JS, GSAP, and Lenis are already present.
- Existing governing design constitution and specification found.
- Styling audit found `src/index.css`, `src/styles/avenize-brand.css`, `src/styles/avenize-design-constitution.css`, and multiple later-loaded override/refinement stylesheets (`app-brand-overrides.css`, `avenize-brand-final.css`, `avenize-visual-system.css`, `accessibility-overrides.css`, `avenize-final-experience.css`, `avenize-homepage-excellence.css`, `avenize-design-refinement.css`). This indicates a multi-layer cascade that must be mapped before adding more global CSS.
- `src/index.css` imports Tailwind CSS v4 and the brand tokens; `src/main.tsx` imports several additional style layers afterward. The brand stylesheet says it owns global token contract and delegates runtime rules to the constitution stylesheet.
- Implementation: `src/styles/avenize.css` is now the single global stylesheet entrypoint. It imports `src/index.css` first, then the seven existing runtime refinement sheets in their original order, preserving the cascade intent. `src/main.tsx` imports only `./styles/avenize.css` for global CSS; the self-hosted font import remains separate.
- Updated `scripts/check_brand_constitution.py` to enforce the single entrypoint and the base-before-override import order.
- The source files remain modular intentionally; physically concatenating them would make ownership and future maintenance harder. The goal is one entrypoint and one token authority, not one unreadable monolithic file.
- This is a code change on the PR branch, not a production deployment. Typecheck/build/design gates still need to run before merge.
