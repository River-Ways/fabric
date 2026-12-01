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

## Consolidated PR #855 identity (2026-12-01)
- PR: https://github.com/akinsify00511-cpu/fabric/pull/855
- Branch: `fix/avenize-x-consolidated-rebase-20261201`
- Code/tree before this ledger update: head `799bbae69cece4705e9a1ca6d7cf95c4e331592f`, tree `26ad25aafb17f29d254efd5a7bbd4a808719ee54`; tree is identical to previously executed #853 candidate `69f198da`.
- Consolidation compare to #826 branch head `99339b50`: 8 ahead / 0 behind; no merge performed.
- Workflow evidence on identical tree `26ad25a`: Brand Constitution PASS; 1,372 unit tests PASS; Ads readiness gate 12 PASS, 0 FAIL, 3 BLOCKED, 5 NOTE (exit 2 = external NO-GO); Launch Performance/Cloudflare build fail before Vite at dependency audit.
- Corrected in consolidated tree: canonical brand and `fabric` Worker gate; preview script; CI no longer tries absent `runtime/beam` or root Cargo workspace; self-hosted workflow labels parsed accurately and still manual-only; redirect guard tests are wired into `perf:test`.
- Latest audit blockers from exact CI: `cross-spawn` 7.0.0–7.0.6 (1 critical), `react-router` and `react-router-dom` through 7.18.4 (2 high). All reported fixable, but a safe lockfile regeneration is not available in this tool environment. Do not hand-edit integrity or disable fail-high.
- Newly published 2026-12-01 advisories further affect React Router versions below 7.18.5; verify and upgrade to a current patched 7.x release after npm registry/package-lock generation is available. This candidate has not completed an exact-head workflow after rebase.
- Current exact source fixes remain branch-only; #848/#853 drafts are retained pending owner integration. #855 is draft, unmerged.

## Avenize X measurement pipeline expansion (2026-12-01)
- Code commit before this evidence update: `125d33605a5e47b73f8d0dad6914cf14ae254a5f`, tree `1a2dd506e2d9bcd006bcda453e4c1e956217554b`.
- `performance-baseline.mjs` now writes durable JSON under `artifacts/perf/` with commit/tree, profile, method, raw samples and route p50/p95. Output filenames are constrained to safe JSON basenames.
- Route summaries now exclude HTTP failures/timeouts rather than allowing failed navigations to skew percentiles.
- `launch-performance.yml` now runs desktop and mobile-emulated five-sample browser baselines and uploads them with Lighthouse/marketing artifacts.
- The performance job runs a measurement-only `build:perf` (dependency integrity + TypeScript + Vite) after recording the full `security:all` outcome. It uploads measurement artifacts first, then still fails the job if the security gate failed. This does not replace `npm run build`, does not release/deploy, and does not suppress the fail-high audit.
- Local isolated Node 22.16.0 tests for the successful-navigation summary: **6/6 PASS** (syntax checks plus 6 unit tests). This was a temporary harness reconstructed from the fetched source, not a full checkout or Playwright execution.
- Exact-head workflows for `125d3360`: Launch Performance run `46653929573` and Cloudflare PR Build run `46653929523` were in progress at last inspection; Brand Constitution `46653929495` passed; Ads readiness `46653929488` completed with 12 PASS, 0 FAIL, 3 BLOCKED, 5 NOTE and exit 2 (external NO-GO). No p50/p95 values have been observed yet; do not claim the baseline complete until the artifact is retrieved and reviewed.
- Full security audit still blocks the release build: 1 critical cross-spawn and 2 high React Router findings. Registry access/package-lock regeneration is unavailable here; no lockfile was hand-edited and no audit gate was weakened.
