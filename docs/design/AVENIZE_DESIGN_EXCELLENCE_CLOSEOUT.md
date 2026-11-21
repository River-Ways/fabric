# Avenize design excellence closeout ledger

**Issue:** #436 — Design excellence closeout: elevate marketing site and app without redesign drift
**Owner:** Product & UX
**Updated:** 2026-10-10

Statuses are `PASS`, `FAIL`, `BLOCKED`, `NOT RUN`. A `PASS` requires executed
evidence. Absence of evidence is never a pass.

## Findings ledger

| # | Finding | Baseline evidence | Intended change | Reference principle | Files changed | Tests run & outcome | Commit / PR | Production verification | Status |
|---|---|---|---|---|---|---|---|---|---|
| D1 | Marketing and authenticated surfaces lacked a shared, restrained refinement layer for focus visibility, tap targets and reduced motion | Managed challenge blocks live screenshots (see below); source showed ad-hoc focus/tap behaviour | Add one scoped refinement stylesheet: visible `:focus-visible`, ≥44px interactive targets, `prefers-reduced-motion` honouring, no layout/token replacement | GetLayers (selective depth, restrained motion); Textura (interaction craftsmanship) | `src/styles/avenize-design-refinement.css`, `src/main.tsx` | design constitution PASS (hex 594 / baseline 1175, slop 0); UI constitution PASS; anti-slop PASS; UX gate 58 passed / 52 skipped both browsers | PR #440 → `171a8c1` | BLOCKED (Cloudflare challenge) | PASS (code/checks) · BLOCKED (live) |
| D2 | New marketing keyboard-focus UX test failed on Mobile Safari | `visual-regression.spec.ts` focus test red on WebKit, green on chromium | Prime focus with a body click before asserting `:focus-visible` (browser-agnostic) | Playwright cross-browser hygiene | `tests/ux/visual-regression.spec.ts` | `npx playwright test tests/ux/visual-regression.spec.ts` → 10 passed / 8 skipped both projects | PR #440 `29a5222` | n/a (test-only) | PASS |
| D3 | Design reference registry omitted GetLayers / Textura as named references | Registry listed only prior references | Add both with the "usability/identity not copied wholesale" boundary | Reference → principle → pattern → component → verification | `docs/design/AVENIZE_DESIGN_REFERENCE_REGISTRY.md` | design skill stack PASS | PR #440 | n/a (docs) | PASS |

## Verification summary (this update)

Executed locally via `scripts/verify-local-ci.sh` (GitHub-hosted runners are
unallocated — account-level Actions quota; a zero-step red is not a test result):

- typecheck · lint · security:all · schema drift · session lifecycle · design
  constitution · UI constitution · anti-slop · design skill stack · agent
  harness · burn budget · UI contract · localization · governance
  (**RELEASE APPROVED**) — all **PASS**
- unit **1232/1232**; migrations **436/436**; 9 DB/RLS suites **PASS**; build **PASS**
- UX gate (chromium + Mobile Safari) **58 passed / 52 skipped** — the 52 skips are
  unauthenticated-surface guards, not failures

## Blocker (exact dependency)

**Live production verification is BLOCKED.** `avenize.com` and `app.avenize.com`
return **HTTP 403 `cf-mitigated: challenge`** (Cloudflare managed challenge), and
Cloudflare's managed robots.txt overrides the repository file. DNS/TLS are
healthy. Next action (owner): in the Cloudflare dashboard, exclude the
application hosts from the managed challenge and disable the managed
robots.txt/content-signals feature. Until then no browser-level before/after
screenshot or live journey check can be produced, and the challenge is itself a
launch risk (users hit an interstitial; crawlers see 403).

## Remaining items (individually documented, not claimed as done)

- **NOT RUN** — authenticated app journeys (require a real member session and a
  reachable production host; both currently blocked).
- **NOT RUN** — desktop/tablet/mobile before/after screenshot diffs (blocked by
  the challenge).
- **BLOCKED** — Lighthouse/UX in CI (runner allocation; locally the UX gate runs
  and passes, but Lighthouse is a CI-only lane).

## Increment 2026-11-09 — contract and dark-mode regressions closed

Four real defects were found by running the repository's own contracts against
this branch (all reproduced, all fixed, all verified):

| # | Finding | Root cause | Files changed | Verification | Status |
|---|---|---|---|---|---|
| D4 | Landing hero kicker lost the category line | Branch copy said "The Avenue for Business"; `marketingLandingContract.test.ts` requires "The Business Operating System" above the fold (present on main) | `src/pages/LandingCanonical.tsx` | `marketingLandingContract.test.ts` PASS | PASS |
| D5 | Deploy contract asserted the forbidden routing model | `deployContract.test.ts` still required `custom_domain: true` while `wrangler.jsonc` correctly uses the live zone routes (`name: fabric`, `zone_name`), which `verify-cloudflare-production.mjs` enforces and `CLOUDFLARE_PRODUCTION.md` mandates | `tests/frontend/lib/deployContract.test.ts` | `deployContract.test.ts` PASS; `verify:cloudflare-config` 32/32 | PASS |
| D6 | Business home used ad-hoc state copy | `check_redesign_closeout.mjs` requires the canonical state vocabulary; the command center used "Refreshing your business picture…" / "Some business data could not be loaded…" | `src/components/BusinessCommandCenter.tsx` | `avenize:redesign:check` PASS | PASS |
| D7 | Static marketing homepage ignored system dark mode | CSS specificity: the dark overrides used `.home-hero` etc. while the light rules use `.avenize-home .home-hero`, so the dark rules could never win (7 selectors, incl. unreadable text/border colours) | `public/discovery.css` | `tests/ux/public-theme.spec.ts` PASS; UX suite 42 passed / 0 failed | PASS |

Branch: `redesign/lean-closeout` (PR #676). Commits: `a08e7ad`, `a72f9fe`, `81e519c`.
Local verification on the branch tip: tsc clean; 1380/1380 unit tests; UX suite
42 passed / 0 failed (chromium + Mobile Safari); design constitution, UI
constitution, anti-slop, design skill stack, design intelligence and
`avenize:redesign:check` all PASS; `verify:cloudflare-config` 32/32;
`verify:cloudflare-build` 48 checks PASS (with real Supabase build inputs).

Still outstanding (unchanged, owner/infrastructure dependent): live browser
screenshots and authenticated journeys are blocked by the Cloudflare managed
challenge; CI lanes are blocked by the runner-allocation outage (REL-01);
independent review is blocked by sandbox quota (REL-02).

## Increment 2026-11-09 (2) — Conversion & Product Experience

One complete visitor-to-product journey, not more polished screens.

| Priority | Item | Outcome | Verification |
|---|---|---|---|
| P0 | Marketing positioning | Landing states what Avenize does and why, above the fold | `conversion-journey.spec.ts` (landing value proposition) |
| P0 | Conversion paths | Landing → platform exploration → feature → signup, with pricing reachable | journey spec + `conversionJourney.test.ts` |
| P1 | Product storytelling | All 8 feature pages now show a real workflow ("How it works"), what you manage, why it connects, related areas, who it is for | `conversionJourney.test.ts` (grounded lifecycle values) |
| P1 | Reproducible journey | A local, challenge-independent journey test exists | `tests/ux/conversion-journey.spec.ts` (6 tests, both browsers) |

Files: `src/pages/LandingCanonical.tsx` (#platform section + nav), `public/features/*/index.html`
(8 pages), `tests/ux/conversion-journey.spec.ts` (new), `tests/frontend/lib/conversionJourney.test.ts` (new).

Grounding: every workflow step uses a real lifecycle value from the migrations
(deals prospect/qualified/proposal/negotiation/won; invoices draft/sent/overdue/
paid; tasks open/in_progress/waiting/resolved/closed). Nothing invented.

Verified on the increment tip: tsc clean; 1385/1385 unit tests; UX suite 48
passed / 0 failed (chromium + Mobile Safari); all design + Cloudflare gates PASS;
production build clean; Cloudflare artifact check 48/48.

### PR #676 scope control (rule 3)

Reviewed the branch boundary before extending it: 131 files, all frontend
(`src/`, `public/`, `tests/`, `src/styles`) plus the Cloudflare production
verifier, `wrangler.jsonc`, two design scripts and two `predev`/`prebuild`
font-copy hooks. **Zero `supabase/` or `.github/` changes.** No dependency or
runtime change. The branch is a presentation-layer change and does not touch the
security candidate's surface.

Still outstanding for this increment: app-wide consistency across the remaining
app pages (AvenizePageHeader covers 37 of 157), and authenticated end-to-end
journeys (blocked on the live challenge / a seeded staging environment).
