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

Same gate, same machine, before and after committing the regenerated artifacts:

| State | Compliance | Verdict | Blocking |
| --- | --- | --- | --- |
| Before (artifacts stale) | 80.0% (8/10) | RELEASE BLOCKED | `supabase.contract.deterministic` |
| After (artifacts regenerated + committed) | 90.0% (9/10) | **RELEASE APPROVED** | none |

`edge.functions` remains `UNKNOWN` because Deno is not installed locally; CI
installs it via `denoland/setup-deno@v2`. It is not a failure.

Determinism was verified: a second regeneration produced no change, for both
`generate_contract_manifest.py` and `generate_supabase_manifests.py`.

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

`CIRCLE_TOKEN` (B2), branch-protection read (needed before any required-check
change), and a Deno binary locally for the `edge.functions` gate (CI installs it).

---

## 7. What this report does not claim

- It does not claim CI is green. No runner executed a single step.
- It does not claim the CircleCI root cause is proven. It is a hypothesis
  consistent with the evidence, and §5 gives the one command that settles it.
- It does not claim a deployment succeeded. No deployment was attempted.
