# CI Execution Recovery — 2026-12-02

Scope: diagnose and repair the CI execution failures blocking reliable build,
test and release verification. Two providers report checks on this repository
and they were investigated separately, because a failure in one says nothing
about the other.

**Verdict:** both providers are failing to *execute* work, and neither failure
is a code failure. One real repository defect was found behind the outage and
fixed. Restoring execution itself is owner-credential-gated.

---

## 1. GitHub Actions

### Root cause

The account's included Actions allowance is exhausted, so GitHub allocates no
runner. Every job fails ~3 seconds after creation, before any step runs.

The distinguishing field is `runner_id`, not the run conclusion. A job that
fails before allocation reports `failure` exactly like a job that ran and
failed, which is why this has repeatedly been misread as a test failure.

Measured on 2026-12-02:

| Evidence | Value |
| --- | --- |
| `runner_id` on sampled jobs | `0` |
| `runner_name` | `""` |
| `steps` executed | `0` |
| Job duration | 3–6 s |
| Job log | HTTP 404 `BlobNotFound` — no log blob exists |

`BlobNotFound` is the decisive artefact: a job that ran always has a log blob.
There is no log because nothing executed.

### Onset — corrected

Prior session notes recorded the outage as continuous since 2026-10-02. That is
wrong, and the correction matters: allocation was working as recently as
**2026-12-01T16:30Z** (`runner_id=1000309504`, 7 steps, success).

| Timestamp (UTC) | Run | Allocated |
| --- | --- | --- |
| 2026-12-01T16:30:15 | 46691954038 | 1/1 ✅ |
| 2026-12-01T17:01:27 | 46698212595 | 3/3 ✅ |
| 2026-12-01T17:03:57 | 46698710444 | 1/1 ✅ |
| 2026-12-01T17:04:18 | 46698779819 | 11/16 ⚠️ partial |
| 2026-12-01T17:04:59 | 46698915217 | 1/1 ✅ (last allocation) |
| 2026-12-01T17:06:43 | 46699260541 | 0/1 ❌ (first starved) |
| 2026-12-02T22:20:05 | 46983884334 | 0/8 ❌ |

The partial allocation at 17:04:18 — 11 jobs got runners and 5 did not, in the
same workflow — is the signature of an allowance running out *during* a
pipeline, not a configuration error.

**Onset window: 2026-12-01T17:04:59Z → 2026-12-01T17:06:43Z.**

### Why the allowance ran out

Measured, not estimated:

- One push to a PR branch fans out to **18 workflow runs / 54 jobs**
  (measured on PR #862 head `d0192dc`).
- Mean job duration **1.01 min** (n=42 allocated jobs).
- Therefore **~55 job-minutes per push**.
- **1,261 runs** were created between 2026-12-01T16:00Z and 2026-12-02T22:20Z
  — roughly 63 pushes, concentrated on three branches
  (`fix/cloudflare-pr-secret-isolation-20261201` 412 runs,
  `fix/certification-powershell-shell` 228, `feat/support-command-centre` 108).
- ≈ **3,400 job-minutes** consumed against a 2,000-minute allowance.

The allowance was not exhausted by a single bad workflow. It was exhausted by
20 pull-request workflows each running a full gate set on every commit of a
commit storm.

`concurrency`/`cancel-in-progress` is already present on 20/20 pull-request
workflows, so cancellation is not the missing control. The binding constraint
is fan-out: ~55 job-minutes per push is more than the plan supports at this
commit cadence.

---

## 2. CircleCI — a separate provider, a separate investigation

CircleCI is connected to this repository and posts 14 `ci/circleci: <job>`
commit statuses on every pull request. It is not the same failure as GitHub
Actions and was investigated independently.

### The repository has no CircleCI configuration

Proven three ways:

1. `.circleci/` does not exist in the working tree.
2. `git log --all -- .circleci` is empty across the **full** history (the clone
   was unshallowed before this check).
3. GitHub code search for `path:.circleci` and for `circleci` returns
   **0 results** across the repository.

No workflow, doc or script in the tree references CircleCI either.

Therefore the pipeline definition is stored **outside this repository** (in the
CircleCI project settings) and cannot be read or corrected from code.

### No CircleCI job ever executes

Every pipeline shows the same shape: 14 jobs go `pending` at T and `failure` at
T+1s. Reproduced on multiple commits:

| Commit time | Jobs | pending | failure |
| --- | --- | --- | --- |
| 2026-12-02T12:55:13 | 14 | 12:55:13 | 12:55:17 |
| 2026-12-02T12:57:03 | 14 | 12:57:03 | 12:57:04 |
| 2026-12-02T22:20:03 | 14 | 22:20:03 | 22:20:04 |

Fourteen container-based jobs cannot start, run and fail within one second.
These are rejections at job-creation time, not test results.

The consistent instant failure across all jobs is characteristic of a
plan/credit/quota rejection. That is a **hypothesis, not a measurement**: no
CircleCI API token exists in this environment, so the authoritative reason
cannot be read. The exact command that resolves it is in §5.

### CircleCI adds no coverage

The 14 CircleCI job names are a **strict subset** of the jobs in
`.github/workflows/ci.yml`:

```
agent-harness, anti-slop, database-tests, design-constitution, edge-functions,
lint, localization-gate, schema-drift, session-lifecycle, typecheck,
ui-constitution, ui-contract, unit-tests, ux-tests
```

Every one of these already runs in `ci.yml`. CircleCI duplicates the same gates
on a second provider and consumes a second allowance for work that is already
covered. Disabling the CircleCI project would remove duplicated execution with
**zero** loss of gate coverage.

---

## 3. The real repository defect found behind the outage

Because no runner executes, no gate reports. That hides real defects. One was
found and is fixed here.

### Stale generated artifacts make a P1 blocking gate permanently red

`supabase.contract.deterministic` regenerates
`supabase/contract/production_contract.json` and fails if the result differs
from the committed file. On `main` (`ee85366`) it fails:

```
COMPLIANCE: 80.0%  (8/10 passed)
VERDICT:    RELEASE BLOCKED
SEVERITY:   P0=0 P1=2 P2=0 P3=0 P4=0
Blocking reasons:
  - FAIL:supabase.contract.deterministic
```

Cause: commit `54d587b2` added
`supabase/migrations/20261117210000_sarah_atomic_daily_quota.sql` but did not
regenerate the generated artifacts. The committed manifest omits both objects
the migration creates:

| Object | Committed manifest | Regenerated |
| --- | --- | --- |
| `sarah_daily_usage` (table) | 0 occurrences | 1 |
| `consume_sarah_daily_quota` (function) | 0 occurrences | 2 |

Seven generated artifacts had drifted: `production_contract.json`, the
`contract_integrity_seed.sql` it emits, and five `supabase/constitution/*`
manifests (`index`, `policy`, `rpc`, `schema`, `trigger`).

This is not a cosmetic warning. `supabase.contract.deterministic` is
`severity: P1, blocking: true`, so **every commit — on `main` and on every open
PR — is `RELEASE BLOCKED`** until the artifacts are regenerated. The
`governance` CI job would also fail on its `git diff --exit-code` step.

The gate is correct; the committed artifact was wrong.

---

## 4. Independent verification

CI cannot produce evidence while no runner is allocated, so verification used
the repository's zero-cost route (`scripts/verify-local-ci.sh`), which runs the
same commands `ci.yml` runs.

### The fix restores the governance gate

Same gate, same machine, same Deno binary, before and after committing the
regenerated artifacts:

| State (with Deno) | Compliance | Verdict | Failing gate |
| --- | --- | --- | --- |
| `origin/main` `ee85366` (artifacts stale) | 90.0% (9/10) | RELEASE BLOCKED | `supabase.contract.deterministic` |
| This branch (regenerated + committed) | **100.0% (10/10)** | **RELEASE APPROVED** | none (P0–P4 = 0) |

The delta is exactly **one gate**. That is the honest measure: the comparison
above holds the environment constant.

Earlier revisions of this report quoted `main` at 80.0% (8/10). That figure was
measured **without** a Deno binary, where `edge.functions` reports `UNKNOWN`
instead of `PASS`. Quoting 80% → 100% mixed two environments and overstated the
improvement by one gate. Both figures are real, but only the like-for-like pair
is meaningful:

| Environment | `main` | this branch |
| --- | --- | --- |
| no Deno (`edge.functions` UNKNOWN) | 80.0% (8/10) | 90.0% (9/10) |
| with Deno (`edge.functions` PASS) | 90.0% (9/10) | **100.0% (10/10)** |

Deno is free to install locally, so the gate does not have to stay blocked:

```
npm i deno --prefix /tmp/deno-install
DENO_BIN=/tmp/deno-install/node_modules/.bin/deno bash scripts/check_edge_functions.sh
```

Result: `PASS` for every edge function, `21 passed | 0 failed` on the Deno test
suites.

**This 100% is branch-specific evidence, not a release approval.** It shows the
proposed fix removes the blocking failure. It says nothing about `main`,
production, or the Ads Gate.

### The regeneration is additive only — independently checked

Determinism alone does not prove correctness: a generator could be stable and
still drop objects. The object sets were therefore diffed between `origin/main`
and this branch directly from the committed JSON:

| | before | after |
| --- | --- | --- |
| tables | 543 | 544 |
| views | 6 | 6 |
| functions | 644 | 645 |
| buckets | 10 | 10 |
| `objects[]` | 1203 | 1205 |

- **Added (2):** `table sarah_daily_usage`, `function consume_sarah_daily_quota`
- **Removed (0)** — no object disappeared, so there is no silent regression

Both added objects carry `defined_in = 20261117210000_sarah_atomic_daily_quota.sql`,
which is the migration identified in §3, and that migration's `CREATE` statements
are exactly `public.sarah_daily_usage` and
`public.consume_sarah_daily_quota`. Source and artefact agree.

Determinism was verified separately: a second regeneration produced no change
for both `generate_contract_manifest.py` and `generate_supabase_manifests.py`.

### This defect has now happened twice

`docs/operations/ADS_GATE_RECONCILIATION_2026-10-14.md` §4 already recorded the
contract manifest as "stale on `main` (real defect, fixed)" and listed it as
fixed. It regressed on 2026-11-17 when `54d587b2` added a migration without
regenerating.

The gates that should catch this (`contract-manifest` in CI, and
`supabase.contract.deterministic` in governance) are both correct and both
blocking. They did not run, because no runner was allocated. So the guard
exists but was not reachable at the moment it was needed.

The durable fix is at authoring time, not at gate time: a migration that adds a
table or function must be followed by both generators in the same commit. That
rule is now recorded in `AGENTS.md`. A pre-commit hook would enforce it
mechanically; that is deliberately **not** added here because it changes every
contributor's local workflow and should be an explicit team decision.

### PR #862 (Executive Insights) — verified independently

The PR's own description says no local test or build was performed and that the
13–14 failing CircleCI checks were undiagnosed. Run at head
`d0192dc1983522be5e987d5b284c8b6ed031a148`:

| Gate | Result |
| --- | --- |
| `npm ci` | pass |
| `npm run typecheck` | pass (exit 0) |
| `npm run lint` | pass (exit 0, warnings only) |
| `npm run test:unit` | **1377/1377 passed** (148 files) |
| `npm run build` | pass (exit 0) |
| `check-accessible-button-names.mjs` | pass |
| Full local route (20 gates) | 20 PASS, 1 FAIL, 1 BLOCKED |

The single FAIL is `governance contracts` — the same pre-existing stale-artifact
defect, reproduced identically on `main` as the control experiment. It is not
introduced by the PR, and it disappears once the regenerated artifacts are
committed (verified: `RELEASE BLOCKED` → `RELEASE APPROVED` in the PR worktree).

**Conclusion: the CircleCI red on PR #862 is not a code failure.** Its failures
are infrastructure. The PR is clean on every executable gate.

### Why #862 reports 1377 tests and this branch reports 1372

A five-test difference between two branches is only meaningful if the base
relationship is known, so it was checked rather than assumed:

| Check | Result |
| --- | --- |
| `git merge-base c88c70bc d0192dc` | `ee85366` — the current `origin/main` head |
| Is #862 an ancestor of this branch? | **No** — the branches are independent |
| Test files differing between the two heads | exactly one: `tests/frontend/lib/executiveInsights.test.ts` (present on #862, absent here) |
| Tests in that file, run on its own at `d0192dc` | **5 passed** |

So 1372 + 5 = 1377 and 147 + 1 = 148. The delta is entirely the test file the
PR itself adds, and the two counts are not otherwise comparable — they are two
different trees measured on the same base.

---

## 5. What changed

| File | Change |
| --- | --- |
| `supabase/contract/production_contract.json` | regenerated (deterministic) |
| `supabase/migrations/20260822160000_contract_integrity_seed.sql` | regenerated (emitted by the same generator) |
| `supabase/constitution/{index,policy,rpc,schema,trigger}-manifest.json` | regenerated (deterministic) |
| `scripts/diagnose-ci-execution.mjs` | **new** — separates infrastructure failure from code failure for both providers |
| `docs/operations/CI_EXECUTION_RECOVERY_2026-12-02.md` | this report |

No gate was disabled, weakened or removed. No application code changed. No
workflow trigger was narrowed — narrowing a required check risks leaving it
permanently `Expected` and deadlocking every PR, and branch protection cannot be
read with the available token (HTTP 403).

`scripts/diagnose-ci-execution.mjs` exits `0` when both providers execute work,
`1` when either is failing to execute, and `2` when state cannot be determined.
It never guesses: with no CircleCI token it reports `BLOCKED` and states only
what is provable.

---

## 6. Remaining blockers — owner action required

These cannot be closed from the repository.

### B1. Restore GitHub Actions allocation (blocks all CI evidence)

The allowance is exhausted. No workflow edit restores allocation.

1. GitHub → **Settings → Billing and plans → Plans and usage** — confirm the
   Actions spending limit is not `$0` and the included minutes are not consumed.
2. Re-run `.github/workflows/runner-probe.yml` (single job, no dependencies).
   `PROBE COMPLETED SUCCESSFULLY` means allocation has recovered.
3. Confirm the commit cadence is sustainable. At ~55 job-minutes per push,
   2,000 minutes supports ~36 pushes per month. Either reduce fan-out, add a
   self-hosted runner (free, does not consume included minutes), or move plan.

### B2. Decide the CircleCI project

CircleCI duplicates 14 gates that already run in `ci.yml` and cannot be
configured from this repository.

1. Confirm the failure reason:
   `CIRCLE_TOKEN=... node scripts/diagnose-ci-execution.mjs`
   The script prints the compiled config source, so it also reveals where the
   out-of-repo pipeline definition lives.
2. Recommended: **disable the CircleCI project**. Zero coverage loss, removes a
   second allowance dependency and 14 permanently-red checks from every PR.
3. If it is kept, its config must move into `.circleci/config.yml` in this
   repository so it is reviewable and reproducible like every other gate.

### B3. Credentials not available in this environment

`CIRCLE_TOKEN` (B2) and branch-protection read (needed before any required-check
change).

Deno is **no longer** a blocker — it is free and installs locally in seconds
(`npm i deno --prefix /tmp/deno-install`), which takes the `edge.functions` gate
from `BLOCKED` to `PASS` and governance from 90.0% to 100.0%. See §4.

---

## 7. What this report does not claim

- It does not claim CI is green. No runner executed a single step.
- It does not claim the CircleCI root cause is proven. It is a hypothesis
  consistent with the evidence, and §5 gives the one command that settles it.
- It does not claim a deployment succeeded. No deployment was attempted.
