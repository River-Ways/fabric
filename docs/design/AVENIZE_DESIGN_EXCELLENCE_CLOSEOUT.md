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
