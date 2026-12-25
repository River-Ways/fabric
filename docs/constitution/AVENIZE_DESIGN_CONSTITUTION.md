# AVENIZE DESIGN CONSTITUTION

**Status:** Governing product implementation law. **Version:** 4.0 (2026-12-25)

The brand identity is governed by `AVENIZE-BRAND-CONSTITUTION.md`. This document governs product implementation. If an implementation conflicts with the brand constitution, the brand constitution wins.

## D1 — Human-first expression
Avenize must feel clear, connected, calm, capable and alive. The user should feel that this is their app for them and their business. AI is capability, not visual identity.

## D2 — Dark-green-led visual system
Use Forest `#12372A`, Parchment `#F5F1E6`, Obsidian `#101614`, Slate `#55615C`, Emerald `#0F7A55` and Solar Gold `#D9A21B` through canonical `--av-*` tokens. Forest leads primary actions; parchment grounds light surfaces; obsidian anchors text and dark surfaces; emerald and gold communicate meaningful status/accent. Red remains reserved for errors. Do not revive navy/blue/cyan, electric lime or neutral-only identity rules.

## D3 — Typography
Canonical CSS declares Fraunces/Newsreader/Georgia for display, Plus Jakarta Sans/Inter/system sans for product UI, and JetBrains Mono/system mono for technical values. A font is not described as bundled until licensed font files are shipped and browser-tested. No third-party font service may be loaded at runtime.

## D4 — Object-first design
The primary visual unit is the business object, not a generic dashboard widget. Important objects make identity, status, relationship, context and next action understandable. Example: Lead → Request → Quote → Accepted → Order → Revenue.

## D5 — Human language
Use plain language before technical language. Explain the outcome, current state and recovery action. Do not expose raw provider errors or internal identifiers to ordinary users.

## D6 — Four-state experience contract
Every asynchronous journey distinguishes Loading → Success → Error → Empty. Add partial, offline, permission and recovery states where the workflow requires them.

## D7 — Motion
Motion communicates direction, continuity, state, progress or completion. Use 100ms immediate, 200ms ordinary, 280ms structural and 360ms emphasis timings with `cubic-bezier(0.2, 0, 0, 1)`. Respect `prefers-reduced-motion`.

## D8 — One language across surfaces
Marketing, pre-signup onboarding, app, Sarah, mobile and documents share one identity. Their layouts may differ, but the brand does not.

## D9 — Photography
Prefer real people, real businesses and natural working environments. Generated assets must not make the product feel synthetic.

## D10 — Canonical components
Reuse canonical Avenize components before creating new primitives. Document the reason and inventory update for any new canonical component.

## D11 — Accessibility
WCAG 2.2 AA is the baseline: contrast, visible focus, semantic structure, labels, keyboard navigation, screen-reader announcements and reduced-motion support. Critical workflow accessibility defects block release.

## D12 — Responsive design
Design mobile-first. Dense desktop workflows must become usable mobile compositions, not compressed desktop layouts.

## D13 — Token-only styling
Runtime brand colour must resolve through `--av-*` tokens. Hardcoded identity colours in product UI are design drift.

## D14 — Brand enforcement
`scripts/check_brand_constitution.py` is a mandatory CI gate. It enforces the current green-led palette, typography stacks, retired identity removal, text-only wordmark direction, no third-party font loading and the Cloudflare production release boundary.

## D15 — Acceptance
A screen must make its purpose and next action clear, communicate meaningful business objects and states, use canonical tokens/components, work across breakpoints, meet accessibility requirements and use purposeful motion.
