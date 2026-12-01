# Avenize engineering evidence ledger — 2026-12-01

This ledger records current repository identity and exact candidate evidence. It is not release authorization.

## Repository snapshot
- Main: `ee853666ec98fde08273db0f83dad35f6829b227`
- Main tree: `5e585da392eea10620c3b3d3c2d262a9e3d6702d`
- Main unchanged by this run; no merge or production deployment.

## Implementations advanced in this run

### PR #853 — make redirect-boundary tests executable
- URL: https://github.com/akinsify00511-cpu/fabric/pull/853
- Parent PR #848 head: `cb613d4393f4b0eb2c6a6f59580541e75178d872`
- Parent tree: `6f122bd80cd49f07d138647e03a2f86a349d0d0b`
- Branch head: `446b31f3e77704f60d2934364dd4e2cd94d72039`
- Tree: `940e28ac66afb33644016b4caf11b34e6f41047d`
- Files: `scripts/avenize-x/performance-baseline.mjs`, `scripts/avenize-x/performance-navigation-boundary.mjs`, `scripts/avenize-x/performance-navigation-boundary.node.mjs`, `package.json`.
- Defect: PR #848 added a redirect guard test file, but the `perf:test` package script did not invoke it.
- Fix: extract the route handler for unit testing; add four route behavior tests; wire metrics, origin and route tests into `npm run perf:test`.
- Local evidence (Node 22.16.0): temporary isolated harness, syntax checks and **13/13 test assertions pass** (4 metrics, 5 origin, 4 route-boundary). The tests were transferred from reviewed source into a temporary harness because the container cannot resolve GitHub; this is NOT exact-worktree npm execution, full dependency install, Playwright browser execution, or GitHub Actions certification.
- PR #848 Cloudflare preview build/deployment was reported successful by Cloudflare bot on its exact head `cb613d4`, deployment `3f024556`. This does not certify #853.

### PR #854 — fix two executed Ads Gate candidate CI failures
- URL: https://github.com/akinsify00511-cpu/fabric/pull/854
- Parent PR #617 branch head when created: `d7b9c3feaafc28222b2a3958d4a1c54e8e5ec8cd`
- Parent tree: `1adab9b309fc27f47ef920ea14e63014bced3940`
- Branch head: `18093fa64c41e78aed8e1680cbec9127f3844e9c`
- Tree: `59f9fd604041070173542a7bc4029a7d76abf040`
- Files: `index.html`, `src/components/AttendanceQuickAction.tsx`.
- Fix 1: the HTML description now exposes the required canonical brand line “The Avenue for Business” and retains Business Operating System as the product category.
- Fix 2: localStorage failure in timer settings now produces an accessible error toast; settings remain usable for the current view, and the user is told they will not persist.
- Source read-back verified both edits and blob hashes. #854's own workflows/tests have not yet returned a run; no pass claimed.

## Independently observed workflow evidence

PR #617 latest observed branch: `fix/issue-614-convergence-provenance`, head `d7b9c3feaafc28222b2a3958d4a1c54e8e5ec8cd`, tree `1adab9b309fc27f47ef920ea14e63014bced3940`, base `release/pre-ads-combined`. It is open/draft. Compare to main `ee853666`: 700 ahead / 29 behind, diverged; do not merge/rebase without owner integration review.

- Brand Constitution run `46648945782`, job `142647586639`: failed because `index.html` lacked the canonical line. Job log's checkout/log SHA was `a28979647f56ce6f64ab7baa2c938a811f095039`; it is distinct from PR head `d7b9...`.
- Schema Drift run `46648945947`: 8 of 9 jobs succeeded; `dead-ui` job `142647587438` failed at `AttendanceQuickAction.tsx:72 saveTimerSettings` for a silent storage-write catch. Job log checkout SHA likewise must not be conflated with the PR head.
- These were real executed jobs, not runner-zero failures. PR #854 addresses the two source findings; exact-head rerun is pending.

## Critical closeout still blocked / uncertified
- Issue #614 remains open. PR #617 is the canonical, independently reproducible provenance candidate; #827/#829 overlap the same files and must not be merged as parallel provenance stacks. #617 still needs owner merge-method/scope decision and the remaining squash-history GAP-C (#635) / shallow-history GAP-D (#689) disposition.
- Database live probe and disposable PostgreSQL 15/17 replay are not authorized/available in this run; no DB writes or migrations performed.
- Performance baseline has no accepted real browser p50/p95 yet. PR #826's harness requires browser execution; no physical low-end-device or authenticated data-freshness measurements claimed.
- UniFFI-generated Kotlin/Swift bindings and native tests, desktop token/workspace reconciliation, offline draft/reconnect proof, anticipatory authorized summary, exact-head web/browser/accessibility and full cross-platform E2E remain uncertified.
- GitHub Actions has been intermittent: earlier candidates had runner_id=0/zero steps, while #617 now produced executed jobs. Do not label all current failures infrastructure-only; inspect exact head/run/job logs each time.
- No confirmed six-agent concurrency/durable dispatcher. OpenHands A/B/C task evidence supplied by owner does not prove unified handoff; TinyFish wallet remains blocked. No paid spend or top-up.
- Ads Gate remains NO-GO. Payment verification remains last and owner-authorized only. Cloudflare is authoritative; Vercel remains disabled.

## Safety boundary
No merge, production deployment, production database write/migration, billing change, paid runner allocation, secret disclosure, live payment, or user-device runner installation. PRs #853 and #854 are drafts and remain unmerged.
