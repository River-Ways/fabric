# Avenize Visual System v1.1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement a coherent visual hierarchy, 8-point spacing grid, eight-level type scale, full-bleed marketing hero, selective layered glass and restrained ambient light in Avenize.

**Architecture:** Extend the existing `avenize-visual-system.css` foundation and existing LandingCanonical hero rather than creating a second component system. Keep legacy 4px spacing tokens intact for compatibility; add explicit 8px-grid tokens with a documented 4px half-step. Use the already bundled Fraunces, Inter and JetBrains Mono fonts and the existing forest/parchment/obsidian palette.

**Tech Stack:** React, TypeScript, CSS custom properties, Playwright.

**Spec:** `docs/constitution/AVENIZE_VISUAL_SYSTEM_V1.md` and `docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md`.

## Global Constraints

- Preserve the approved forest `#12372A`, parchment `#F5F1E6`, obsidian `#101614`, emerald `#0F7A55`, slate `#55615C`, and gold `#D9A21B` palette.
- Keep Fraunces for editorial display, Inter for product UI and JetBrains Mono for code/data.
- Keep existing legacy spacing variables unchanged; new design work uses the 8px grid tokens.
- Use glass only on explicitly designated floating/focal surfaces; keep ordinary cards opaque.
- Ambient light is restrained and local to selected storytelling surfaces, not a page-wide glow.
- Preserve WCAG 2.2 AA contrast, keyboard access, responsive behavior and reduced-motion support.
- Add no dependencies and make no production deployment or DNS changes.

## Review Focus

- Narrow viewport: full-bleed hero must not create horizontal scrolling.
- Reduced motion: ambient styling must remain static and non-essential.
- Unsupported backdrop-filter: glass must fall back to an opaque readable surface.
- High-density product surfaces: 8px tokens must not silently change existing 4px legacy layouts.
- Font fallback: type hierarchy must remain legible when bundled display fonts are unavailable.

---

### Task 1: Pin the new visual contract with browser tests

**Files:**
- Modify: `tests/ux/visual-system.spec.ts`
- Modify: `.github/workflows/ux-tests.yml`

**Interfaces:**
- Consumes: current public landing route and CSS entrypoint.
- Produces: Playwright coverage for the 8px grid, type scale, full-bleed hero, ambient layer and selective glass focal surface.

- [x] **Step 1: Add failing tests** named:
  - `uses the canonical 8px grid and eight-level type scale`
  - `renders a full-bleed ambient hero with a selective glass focal surface`
- [ ] **Step 2: Run** `npm run test:ux -- --grep "canonical 8px grid|full-bleed ambient hero"`; expected: the new assertions fail because the tokens and opt-in classes are not implemented yet.
- [x] **Step 3: Implement the minimum CSS and markup changes in Task 2.**
- [ ] **Step 4: Re-run the focused tests and the full `npm run test:ux` suite.** Expected: pass with no horizontal overflow at 390px.

### Task 2: Implement the visual foundations and landing hero

**Files:**
- Modify: `src/styles/avenize-visual-system.css`
- Modify: `src/pages/LandingCanonical.tsx`

**Interfaces:**
- Consumes: existing semantic brand tokens and existing LandingCanonical hero/business-core elements.
- Produces: `--av-grid-*` spacing tokens; display/H1/H2/H3/H4/body/supporting/caption type roles; `.av-full-bleed-hero`, `.av-ambient-light`, `.av-glass-surface` and dark glass variant.

- [x] **Step 1: Add the 8px grid tokens**, retaining 4px as the only half-step exception and leaving legacy `--av-space-*` tokens unchanged.
- [x] **Step 2: Add the eight-level responsive type scale** (desktop maxima: 56/40/32/24/20/16/14/12px) using the existing bundled font roles.
- [x] **Step 3: Add opt-in hero, ambient-light and glass primitives** with opaque fallback and no perpetual animation.
- [ ] **Step 4: Apply the full-bleed/ambient treatment to the existing public hero and glass to its central business focal surface.**
- [ ] **Step 5: Run focused tests, full UX tests, typecheck and production build.**

### Task 3: Reconcile the written constitution

**Files:**
- Modify: `docs/constitution/AVENIZE_VISUAL_SYSTEM_V1.md`
- Modify: `docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md`

- [x] **Step 1: Document the 8px grid and 4px micro-alignment exception.**
- [x] **Step 2: Document the eight-level type scale and selective surface/hero rules.**
- [x] **Step 3: Check that the docs preserve accessibility, responsiveness, readability and legacy compatibility.**
- [ ] **Step 4: Run design constitution and UI constitution gates.**

## Completion Contract

- Focused and full UX tests run with fresh output.
- Typecheck and build run with fresh output.
- Design/UI constitution gates run with fresh output.
- No production deployment, DNS mutation, or changes to customer data.
- Report implementation, verification, deferred work and exact branch/commit evidence separately.


## Current Execution Ledger

- Implementation branch: `design/avenize-visual-system-v1`, based on `akinsify00511-cpu-patch-1`.
- Completed source changes: 8px grid tokens, 4px half-step exception, eight type roles, opt-in full-bleed hero, restrained ambient light, selective glass with opaque fallback, public landing hero integration, constitution updates and UX workflow wiring.
- Static source contract check: 24/24 assertions passed (tokens, applied hierarchy, responsive surfaces, accessibility fallback, tests, workflow wiring and constitution alignment).
- Not run: Playwright focused/full UX tests, typecheck, production build, design constitution gate and UI constitution gate. The available workspace has no checked-out repository or local Node runtime; GitHub Actions has no run for this feature-branch commit because the repository workflow is configured for PRs targeting `main` and pushes to `main`/approved long-lived branches.
- Preview status: Vercel reported `build-rate-limit` for the feature-branch commit; this is a provider build quota status, not a successful application build.
- Production: no production deployment, DNS, customer data or secrets changed.
- Final review: self-review only (no reviewer subagent is available); no independent code review or browser-rendered visual review has been performed.
