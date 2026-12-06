# Avenize visual regression workflow

## Purpose

Avenize uses Playwright screenshot assertions to detect unintended visual changes.
The Avenize design constitution, semantic tokens, typography, component registry,
and workspace/user branding remain the visual authority. Screenshot baselines are
regression evidence, not permission to copy another product's appearance.

## What is covered

The visual regression suite covers the public marketing home, login, and signup
surfaces in both configured Playwright projects (Chromium and Mobile Safari).
Authenticated dashboard and CRM snapshots are opt-in and require a real member
session. They must never use fabricated customer or business data.

The suite waits for network idle and loaded fonts, disables motion during capture,
and compares the viewport screenshot with a committed, project-specific baseline.
Responsive overflow, visible keyboard focus, perspective-tab keyboard behaviour, and
`prefers-reduced-motion` behavior remain explicit browser tests.

## Commands

Run comparison against committed baselines:

```sh
npm run test:visual
```

Generate or intentionally refresh baselines:

```sh
npm run test:visual:update
```

The update command changes screenshot files under the Playwright snapshot
directories. Review every changed image alongside the source diff before
committing it. Never refresh baselines merely to make a failing test green.

## Baseline environment and review

1. Generate baselines using the same operating system image and Playwright browser
   revisions used by the required CI visual job.
2. Keep Chromium and Mobile Safari baselines separate; Playwright project names
   provide project-specific snapshot paths.
3. Review marketing, login, and signup screenshots at their configured viewport
   sizes. Confirm brand mark, Obsidian/Electric Lime tokens, Hanken Grotesk
   typography, focus treatment, spacing, and responsive composition.
4. If a change is intentional, include the before/after rationale in the pull
   request and commit only the reviewed baseline updates.
5. If a change is unintended, fix the implementation and rerun comparison.
6. Authenticated snapshots require an explicitly authorised real test account.
   Do not commit credentials, session state, customer data, or production
   screenshots containing personal information.

## Release-gate rules

- Missing baselines are not a pass. Generate and review them before enabling the
  visual suite as a required merge check.
- A changed screenshot is not automatically acceptable; it requires human review
  and a documented design decision.
- Do not weaken pixel comparison thresholds to hide unexplained drift.
- A browser, operating-system, or font-rendering upgrade may require a deliberate
  baseline refresh with the toolchain change recorded.
- Reduced-motion verification checks computed animation and transition styles
  after the preference is emulated in a real browser context.
- Visual regression does not replace accessibility, interaction, functional,
  responsive, or performance testing.
- Production deployment and release certification remain separate approvals.
