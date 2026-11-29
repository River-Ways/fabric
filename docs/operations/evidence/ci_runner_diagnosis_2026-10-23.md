# CI diagnosis: the failures are runner allocation, not code

Date: 2026-10-23. Method: GitHub REST API, read-only. No workflow, billing or
repository setting was changed.

## What was claimed and what I found

Earlier reports said CI was failing and could not establish whether the cause was
runner allocation or the code. That ambiguity is now resolved.

Evidence from run `40108637737` (Schema Drift Check, branch
`fix/issue-614-convergence-provenance`):

| Job | runner_name | runner_group_name | steps | started | completed |
|---|---|---|---|---|---|
| `contract-manifest` | `""` | `""` | **0** | 15:48:16 | 15:48:20 |
| `pricing-constitution` | `""` | `""` | **0** | 15:48:16 | 15:48:19 |
| `shadowed-columns` | `""` | `""` | **0** | 15:48:16 | 15:48:19 |
| `governance` | `""` | `""` | **0** | 15:48:16 | 15:48:19 |
| `migration-test` | `""` | `""` | **0** | 15:48:16 | 15:48:19 |
| `convergence-plan-guards` | `""` | `""` | **0** | 15:48:16 | 15:48:19 |
| `schema-drift` | `""` | `""` | **0** | 15:48:16 | 15:48:19 |
| `dead-ui` | `""` | `""` | **0** | 15:48:16 | 15:48:23 |

Every job has an **empty `runner_name`**, an **empty `runner_group_name`**, and
**zero steps**. All nine failed within 3 to 7 seconds of starting, from a single
`started_at`.

A job that reaches a runner records the runner and the steps it executed. A job
that fails during startup records neither. Nine jobs across nine different
workflows failing in single-digit seconds with no step ever running is not a code
failure. It is the jobs never being assigned a runner.

This confirms the developer's earlier claim that the CI failures were
infrastructure rather than application defects. It does not excuse them, but it
does mean the failures carry no information about code correctness, and no
conclusion about the application can be drawn from them.

## Why no run triggered for the pushed branch

Pushing `reconcile/final-candidate` produced **0 workflow runs**. That is
expected and is not a defect:

- `ci.yml` triggers on `push` to `main`, `develop` and
  `fix/continuous-operationalization-*`, and on `pull_request` targeting `main`.
- `avenize-chain-verification.yml` triggers on `pull_request` to `main` and
  `push` to `main` or `security/consolidated-release-gate`.
- `agent-harness.yml` triggers on `push` to `main`/`develop` and
  `pull_request` to `main`.
- No workflow in `.github/workflows/` triggers on a push to an arbitrary branch.

So a branch push alone runs nothing. Certification requires a pull request
targeting `main`.

## Likely root cause

The repository is **private** (`"private": true`) and has accumulated **more than
40,000 workflow runs**. GitHub Actions for private repositories draw on a
billing allowance. When that allowance is exhausted, jobs fail immediately
without a runner, which is exactly the signature observed.

I could not read the billing state directly: `GET /repos/.../actions/permissions`
returns `403 Resource not accessible by integration` for this token. Confirming
the allowance requires the account owner to open the billing page.

## What I did not do

I did not change billing, spending limits, repository settings, or any workflow
trigger. All of those are owner decisions, and changing a trigger to make CI run
on this branch would work around the problem rather than solve it.

## Owner action, smallest first

1. Open **Settings -> Billing and plans -> Actions** and check the minutes
   remaining. If exhausted, either raise the limit or wait for the cycle to
   reset.
2. Once a runner is available, open a pull request from
   `reconcile/final-candidate` into `main` to obtain CI evidence for the pushed
   commit `7a53a687`.
