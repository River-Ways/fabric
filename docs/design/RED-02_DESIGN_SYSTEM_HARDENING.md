# RED-02 — Design-system hardening and shared interaction contract

**Status:** Source implementation committed to the redesign branch; executable and rendered verification pending  
**Date:** 2026-11-06  
**Branch:** `redesign/global-excellence-20261106`  
**PR:** [#659](https://github.com/akinsify00511-cpu/fabric/pull/659)

## 1. Findings converted into implementation

### 1.1 One typeface means one typeface

The governing brand constitution specifies Hanken Grotesk Variable as the only Avenize typeface. The runtime had two exceptions:
- the visual system's editorial token pointed to Georgia/Times;
- the product feature visual labels explicitly forced system UI typography.

Both now resolve to `--av-font-product`, which is the Hanken token. The brand gate now asserts these two surfaces rather than checking only the main font token.

The stale `src/index.css` comment that named Geist as the runtime font was corrected to Hanken.

### 1.2 Mobile target baseline

The global mobile rule previously allowed 40px minimum button targets while the redesign programme calls for 44px where practical. The shared button and role-button baseline is now 44px. The brand constitution gate asserts this contract.

This does not prove every bespoke control meets the target; rendered and DOM-level inspection remains part of RED-09 certification.

### 1.3 Light/dark/system mode is now token-driven

The application already had a `BrandingProvider` with Light, Dark, and System modes, but the theme contract was incomplete:
- default workspace colours were legacy blue/green rather than the Avenize neutral/lime palette;
- selected mode updated root variables and a `.dark` class, while app-scoped CSS continued to re-declare light surface tokens;
- Tailwind's dark variant had not been explicitly bound to the class controlled by the provider;
- the theme publisher did not populate all shared surface/elevated/glass/contrast tokens used by the design system; primary-action text contrast was not calculated from a custom workspace colour.

Implemented:
- default light workspace palette now starts from Obsidian, Electric Lime, Mist, White, and Obsidian text;
- default dark palette uses Obsidian-dark canvas/surface, Mist text, and Electric Lime primary/accent; foreground text for primary actions is now selected from the primary colour's sRGB luminance;
- `BrandingProvider` now publishes complete semantic tokens and stable `--avenize-*` aliases, including surface, home background, elevated/glass surface, border, disabled text, and on-primary contrast;
- Tailwind's `dark:` variant now follows the explicit `.dark` class set by Light/Dark/System selection;
- a final `dark-theme-overrides.css` layer maps the app and public surfaces to the selected theme and normalizes common legacy neutral utilities while preserving semantic success/warning/danger colours;
- the dark theme layer is imported last through the single canonical stylesheet entrypoint;
- public homepage and product-story surfaces, legacy neutral utility classes, and primary/gradient action buttons have explicit dark-mode overrides; a system-colour Playwright check covers the public homepage.

Existing saved workspace branding remains user-controlled. This change updates defaults and theme plumbing; it does not rewrite existing business-branding records or production data.

### 1.4 Navigation disclosure and active context

All five shell groups previously declared `defaultOpen: false`, which suppressed the existing active-route fallback. A user could navigate to a route and still see its containing group collapsed.

Implemented:
- removed the hard false defaults so the active route's group opens naturally;
- added `aria-expanded` and `aria-controls` to the group disclosure buttons;
- kept each controlled panel mounted while collapsed so every `aria-controls` target exists; added stable panel IDs; added explicit navigation landmark labels;
- added authenticated Playwright checks for active-route expansion, manual disclosure, and the controlled panel;
- added a keyboard skip link to move directly to the main workspace and labelled the desktop/mobile navigation landmarks.

Role, module, tool-authorization, and direct-route protection logic was not changed.

### 1.5 Shared module page header

The seven core business entry pages — CRM, Projects, Finance, HR, Inventory, Social, and Operations — used different heading sizes, weights, spacing, description colours, and action placement. A canonical `AvenizePageHeader` component and shared responsive style were added, then adopted by 24 pages spanning CRM, Projects, Finance, HR, Inventory, Social, Operations, Campaigns, Accounting, Payments, Settings, Events, Quotes, Tasks, Calendar, Approvals, Payroll, Procurement, Executive Cockpit, Reports, Leads, People, and Requests, and Meetings. Data and workflow logic were left intact. The redesign closeout gate and UI constitution registry now enforce the shared primitive, and the UX suite checks the CRM header at a mobile viewport.

### 1.6 Shared view and filter controls

A canonical `AvenizeSegmentedControl` now provides a single visual and accessible pressed-button group for view/filter selection. It has consistent selected/unselected states, horizontal overflow behavior, a 44px mobile target, and `aria-pressed` semantics. It is adopted by Finance, HR, Operations, Social, Campaigns, Executive Cockpit, Accounting, and Payments. The UI registry and redesign closeout gate enforce this primitive; the Finance UX check verifies selection and mobile sizing.

### 1.6 Keyboard navigation

The app shell now includes a visible-on-focus skip link to the main workspace, labelled desktop and mobile navigation landmarks, and stable disclosure semantics. The canonical landing page, pricing, contact, and growth-resources pages also have a skip link to their main landmark. Large desktop groups progressively show six destinations plus the active destination, with a Show all / Show less control for the rest; collapsed sidebars retain icon navigation. The keyboard UX suite checks that the first Tab reaches the skip link and Enter moves focus to the main workspace.

## 2. Files changed in this pass

- `src/index.css`
- `src/styles/avenize.css`
- `src/styles/avenize-visual-system.css`
- `src/styles/avenize-design-constitution.css`
- `src/styles/dark-theme-overrides.css` (new)
- `src/lib/BrandingContext.tsx`
- `src/components/Shell.tsx`
- `src/components/AvenizePageHeader.tsx` (new)
- `src/components/AvenizeSegmentedControl.tsx` (new)
- `src/styles/accessibility-overrides.css`
- `scripts/check_redesign_closeout.mjs`
- `scripts/ui_constitution_registry.json`
- `scripts/check_brand_constitution.py`
- `tests/ux/navigation.spec.ts`
- `tests/ux/theme-mode.spec.ts` (new)
- `tests/ux/keyboard-navigation.spec.ts`
- `scripts/check_redesign_closeout.mjs`
- `scripts/ui_constitution_registry.json`

## 3. Verification contract added

The brand constitution gate now checks:
- the editorial font token resolves to the canonical product font;
- the product feature visual labels use the canonical font;
- the mobile 44px interactive target baseline exists;
- Tailwind dark variants are bound to the provider-controlled `.dark` class;
- the final dark token layer is wired for authenticated app surfaces.

The UX suite now includes:
- active navigation group expansion, manual disclosure, progressive Show all / Show less behavior, and disclosure semantics;
- shared CRM page header at a 390px viewport;
- keyboard skip navigation to the main workspace and core public marketing pages;
- explicit Light → Dark → Light selection, root mode state, and computed app-surface background;
- the theme test intercepts branding writes so the test does not persist a user's preference.

## 4. Verification status — deliberately not overstated

At the time of this work, the latest observed GitHub Actions jobs for the prior PR head all failed before allocating a runner: `runner_id=0`, no steps, and immediate completion. This is an infrastructure allocation failure, not a test assertion result.

The following remain **not executed / not certified** on the new source:
- TypeScript typecheck and production build;
- Oxlint;
- Python brand and UI constitution gates;
- unit and UX/Playwright tests;
- browser screenshots for public/app at desktop, tablet, and mobile;
- dark/light visual contrast and component-by-component regression;
- keyboard and screen-reader audit;
- performance/Lighthouse.

No pass is claimed for any of these. The next available runner or a permitted local execution environment is required to close this verification gap.

## 5. Remaining design-system work

1. Audit legacy page-specific colours, spacing, typography, density, and surface treatments against the semantic token contract.
2. Verify dark-mode rendering for every major component family, especially inline styles and opacity utility classes not covered by neutral compatibility mappings.
3. Confirm light/dark behavior on the marketing site, onboarding, external portals, and native surfaces.
4. Complete the reusable page, form, table, modal, menu, toast, chart, and business-object patterns.
5. Continue RED-03 shell hierarchy and RED-04 executive-home redesign only after the shared token layer is stable.

## 6. Safety

All changes are on the dedicated redesign branch and draft PR #659. No merge, production write, migration, Cloudflare configuration change, deployment, payment action, paid spend, or ads-gate decision was performed.
