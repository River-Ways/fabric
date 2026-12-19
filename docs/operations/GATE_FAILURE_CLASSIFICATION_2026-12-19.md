# Gate Failure Classification Register

**Measured:** 2026-12-18/19 on PR #975, with #973 as the pre-change baseline.
**Rule:** a check is resolved only when its intended protection still exists. Deleting or silencing a check is not a resolution.

Baseline: 21 checks fail on `main`-based PRs before this work. This register
classifies what can be proven now and names the exact next step for the rest.
Nothing is marked resolved on the strength of a local run alone.

## Resolved in this sprint (local evidence, CI confirmation pending)

| Check | Fix | Local evidence |
|---|---|---|
| Brand Constitution | `index.html` now exposes the constitutional line | `avenize:brand:check` → PASS |
| npm high/critical dependency audit | `react-router-dom` 7.18.4 → 7.18.8, `dompurify` override 3.4.16 → 3.5.1 | `npm audit --audit-level=high --omit=dev` → **0 vulnerabilities** |
| asal5-security | same upgrade (its failing half is the dependency audit) | `security:asal5` PASS, audit clean |
| governance | regenerated contract artifacts committed | `RELEASE APPROVED`, 23/24, blocking failures: none |
| contract-manifest | same commit | `supabase.contract.deterministic` PASS |
| verify | same commit (the failing step rejects uncommitted generated changes) | artifacts now committed; confirm in CI |

Regression check for the upgrade: `typecheck` exit 0, **1377/1377 unit tests**
(148 files), `build` exit 0, publish gate correctly skipped for a non-publishing build.

**Full dependency surface after removing the unused `vercel` devDependency:
44 vulnerabilities (3 critical, 29 high) → 2 moderate, 0 high, 0 critical.**
Justification for removal, verified: Cloudflare is the sole publishing path
(`verify-cloudflare-production.mjs` asserts Vercel Git deploys are disabled), no
`package.json` script references the CLI, and the only workflow that needs it
installs it at runtime with `npm i -g vercel` (`avenize-control-plane.yml:58`).
The devDependency was therefore dead weight carrying the entire advisory cluster.

**`dependency-review` repaired:** `deny-licenses: GPL-2.0;GPL-3.0` was not a
valid license list (semicolons), so the action rejected its own configuration and
never evaluated a dependency. Now a comma-separated SPDX list covering both the
modern (`-only`/`-or-later`) and deprecated identifiers. CI must confirm the job
now executes; if it then fails, that is a real licence finding and should be
treated as one.

## Classification

| Check | Class | Evidence | Next action |
|---|---|---|---|
| Brand Constitution | **Genuine defect — FIXED here** | `scripts/check_brand_constitution.py`: `index.html` did not expose the constitutional line "The Avenue for Business" (`docs/constitution/AVENIZE_DESIGN_CONSTITUTION.md` §1). Local gate now `PASS`. | Verify in CI on this PR. |
| npm high/critical dependency audit | **Genuine defect — FIXED** | `npm audit --audit-level=high --omit=dev` → **3 high** (react-router-dom, dompurify); after the upgrade → **0**. | Confirm in CI; watch routing behaviour on the patch bump. |
| asal5-security | **Genuine defect — FIXED by the upgrade** | Fails at its own "Dependency audit" step; `npm run security:asal5` passes statically. | Confirm in CI. |
| governance | **Genuine process defect — FIXED** | Determinism gate diffs generated artifacts against git HEAD; they were stale. After regeneration + commit: `RELEASE APPROVED`, 23/24, blocking failures none, `edge.functions` UNKNOWN only because deno is absent locally. | Confirm in CI (which installs deno). |
| contract-manifest | **Genuine process defect — FIXED** | `supabase.contract.deterministic` now PASS. | Confirm in CI. |
| verify | **Probably fixed — UNCONFIRMED** | Fails at "Reject uncommitted automated changes"; the artifacts are now committed. | Confirm in CI. |
| 20-point launch security gate | **Genuine defect** | `avenize:security-audit` returns `"Purge Git secrets" — BLOCKED`. Secrets are present in git history (a historical `.env.example` and an example JWT in `ux-tests.yml`). | Decide policy: rewrite history (disruptive) or record a reviewed exception with evidence that the values are publishable and non-privileged. Do not silently drop the check. |
| dependency-review | **Misconfigured check — protection currently absent** | `##[error]Invalid license(s) in deny-licenses: GPL-2.0;GPL-3.0`. The action rejects its own configuration, so it never evaluates a dependency. | Fix `deny-licenses` to valid SPDX expressions; re-run and confirm it evaluates. Until then this protection does not exist. |
| android | **Environment — same root cause as the production P0** | Fails at "Verify the build carries a real Supabase …"; the native build has no `VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY`. | Clears when the build environment is configured. |
| ios | **Environment — same root cause** | Identical failing step. | Same. |
| preview | **Environment — same root cause** | Fails at "Deploy environment preflight". | Same. |
| Workers Builds: avenize | **Intended** | Passed on #968/#973 (publishing the placeholder bundle); fails on #975, whose only build-affecting change is the publish gate. | Clears when the two build variables are set. This failure is the fix working. |
| Workers Builds: fabric | **Pre-existing environment** | Fails on #968 and #973 too, before any change here. | Investigate separately; not on the Customer One path. |
| dead-ui | **UNCLASSIFIED — CI-only** | `python3 scripts/check_dead_ui.py` → `OK: no dead UI (2 reviewed exceptions)` locally, exit 0; CI fails at "Verify no action handler fails silently". | Read the CI log; determine whether the baseline file or the working tree differs. |
| migration-test | **UNCLASSIFIED — likely genuine** | Fails at "Cross-module business journeys", a database test, not a build step. | Run the journey suite against a disposable postgres:15 and read the failing assertion. |
| performance | **UNCLASSIFIED** | Fails at "Start preview server", before any measurement. | Read the log; distinguish server-start failure from a real budget regression. |
| Security invariants | **UNCLASSIFIED** | Fails at "Browser storage audit". | Read the log; this one plausibly encodes a real invariant. |
| Semgrep source security scan | **UNCLASSIFIED** | No local equivalent run (semgrep not installed). | Install semgrep, run the repository ruleset, compare findings with the CI result. |
| Gitleaks secret scan | **UNCLASSIFIED — probably the same history finding** | `npm run security:secrets` passes on the working tree (606 files). Gitleaks scans history. | Confirm it reports the same historical values as the 20-point gate. |
| TruffleHog verified/unknown secret scan | **UNCLASSIFIED — probably the same history finding** | Scans git history. | Same as Gitleaks. |
| MobSFscan source security | **UNCLASSIFIED** | No local equivalent run. | Run the scanner locally and diff against CI. |
| Dependency and repository hygiene | **UNCLASSIFIED** | Fails at "Node dependency audit", the same command as the npm audit above. | Probably the same 3 advisories; confirm from the log. |
| Fail-closed acquisition source gate | **Inherited from main** | This branch changes no workflow or edge-function file (`git diff --name-only origin/main` lists six files, none in `.github/` or `supabase/functions/`), so its verdict is `main`'s. | Fix on `main`; it is the P3 marketing path. |

## What this tells us

- **Four distinct genuine defects** are behind the red wall: the brand line, three
  high dependency advisories, stale generated artifacts, and secrets in history.
- **One check is broken rather than failing** (`dependency-review`), which means a
  protection people believe exists does not.
- **Four failures are the same missing-configuration root cause** as the production
  P0 (`android`, `ios`, `preview`, `Workers Builds: avenize`). One owner action
  clears all four.
- The remaining checks need a completed CI run before they can be classified
  honestly. They are listed as UNCLASSIFIED on purpose.

## Order of work

Done in this sprint: dependency upgrade; contract artifact regeneration; brand line.

Remaining:

1. Repair `dependency-review` configuration (a broken check is worse than a failing one).
2. Owner decision on git-history secrets (clears `20-point`, likely Gitleaks/TruffleHog).
3. Configure the build environment (clears `android`, `ios`, `preview`, `Workers Builds: avenize`).
4. Classify the remaining UNCLASSIFIED checks from a completed run.
