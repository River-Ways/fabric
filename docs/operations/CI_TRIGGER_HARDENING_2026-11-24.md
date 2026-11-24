# CI trigger hardening — 2026-11-24

## Defects addressed

The current PR #817 candidate had two avoidable weaknesses:

1. The convergence job invoked its regression modules through dotted imports under the top-level `tests` name. The repository has no `tests/__init__.py`; direct script execution avoids depending on namespace-package resolution or an unrelated installed `tests` package.
2. The canonical CI workflow injected `SUPABASE_TEST_URL` and `SUPABASE_TEST_KEY` from repository secrets at workflow scope. A full workflow read and repository code search found no consumer of either variable. Workflow-level injection exposed unused credentials to every job, including jobs that execute PR-controlled code.

## Changes

- Invoke each regression file directly with Python, preserving both suites and their fail-closed assertions.
- Keep the exact commands pinned by `tests/test_schema_drift_convergence_gates.py`.
- Remove the two unused secret environment variables from `.github/workflows/ci.yml`.
- Add a regression assertion that those secret names do not return to the canonical CI workflow.
- Preserve read-only workflow permissions and all existing job definitions.

## Candidate identity

- Repository: `akinsify00511-cpu/fabric`
- PR: https://github.com/akinsify00511-cpu/fabric/pull/817
- Branch: `openhands/ci-pull-request-trigger-release-branches`
- Parent before this change: `88946a5721b37181887acdda8684cec773512e07`
- Base: `main` at `4c2f8565e3537491b9212b8e4d92f6a255358579`

## Verification boundary

- GitHub Actions on the preceding head `88946a5721b37181887acdda8684cec773512e07` created the convergence and canonical CI jobs but returned empty step lists. No workflow test result was produced.
- `tests/__init__.py` was checked and is absent on this branch; direct-file invocation removes that import-path dependency.
- Repository code search found the two Supabase test secret declarations only in the canonical workflow. The workflow itself contains no consuming step.
- This change is source-level hardening. The new workflow must execute on a functioning runner before the regression tests or CI suite can be called passing.
- No database, production endpoint, credential value, migration, deployment, or paid runner was used.

## Changed files

- `.github/workflows/ci.yml`
- `.github/workflows/schema-drift.yml`
- `tests/test_ci_pull_request_trigger_covers_release_branches.py`
- `tests/test_schema_drift_convergence_gates.py`
- `docs/operations/CI_TRIGGER_HARDENING_2026-11-24.md`

## Isolated regression execution

After the implementation commit, both committed test files were executed directly with Python in an isolated temporary fixture containing the exact test sources and the relevant workflow sections read back from the candidate:

- `python3 tests/test_ci_pull_request_trigger_covers_release_branches.py` — 5 tests passed.
- `python3 tests/test_schema_drift_convergence_gates.py` — 4 tests passed.

The fixture reproduces the workflow trigger, path filters, guard-job commands, read-only permission, and removal of the two unused secret declarations. This is a focused isolated harness, not a full repository checkout and not a substitute for GitHub Actions execution. The new PR-head workflow run has not yet returned an executable runner result.
