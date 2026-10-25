# CI Runner-Allocation Outage — evidence, 2026-10-25

Supersedes the onset figures in `CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md`.
Every number here was measured from the Actions API on 2026-10-25; none is
carried over from an earlier session's note.

## Measurement method

`runner_id` is the only field that proves a runner was allocated. A job that
fails *before* allocation still reports `conclusion: failure`, so a run
conclusion cannot distinguish "the code failed" from "no machine was ever
assigned". Every figure below counts `runner_id > 0` per job.

## Current state

| Measure | Value |
|---|---|
| Jobs sampled (100 most recent runs) | 315 |
| Jobs allocated (`runner_id > 0`) | **0** |
| Jobs unallocated (`runner_id = 0`) | **315** |
| Sampling window | 2026-10-24T19:19Z → 2026-10-25T15:28Z |
| Non-Dependabot runs scanned for any allocation | 300 |
| Allocations found among those 300 | **0** |
| Total workflow runs in repository (`total_count`) | 40,000 |

A typical unallocated job: `runner_name: ''`, `steps: 0`, `started_at` and
`completed_at` ~3 seconds apart. The job never reached a machine.

## The Dependabot contrast is not a counter-example

Dependabot runs still allocate. Newest measured: `2026-10-19T05:29:42Z`,
`runner_id: 1000093298`, 5 steps, `success`. Three consecutive Dependabot runs
that day each allocated and ran 5 steps.

This does not indicate the account can run jobs, because GitHub exempts
Dependabot from the mechanisms that would otherwise block them: Dependabot runs
on standard hosted runners **do not consume included Actions minutes** and
**bypass Actions policy and disablement checks**. Its survival is expected under
this failure mode, so it cannot be used to argue the cause is repository
configuration.

## Repository-side causes eliminated

- `.github/workflows/runner-probe.yml` (on `main`) is deliberately minimal:
  `permissions: {}` and no `uses:` references at all. It still fails
  `runner_id: 0`, `steps: 0`. Nothing in workflow *content* can produce that,
  which eliminates action allowlisting, action resolution and checkout.
- Probe history: 7 runs, every one `workflow_dispatch`, every one `failure`
  (newest 2026-10-24T18:20Z).
- Workflow runner labels in the tree are standard (`ubuntu-latest`,
  `ubuntu-22.04`, `ubuntu-24.04`, `macos-latest`) apart from one explicitly
  self-hosted lane (`[self-hosted, Windows, X64, avenize-free]`).
- Scheduled-triggered runs fail identically, so a fork-based cause is excluded.

## What cannot be determined from here

`/repos/{owner}/{repo}/actions/permissions`, `/actions/runners`,
`/actions/runners/registration-token` and
`/users/{user}/settings/billing/actions` all return **HTTP 403
"Resource not accessible by integration"**. The token is valid and
repository-scoped, but lacks the administration and billing scopes needed to
read the account-level state. The quota number itself is therefore not
observable from a session, and the account-level cause cannot be confirmed
here — only the allocation behaviour can be.

## Owner action

1. Settings → Billing and plans → confirm the Actions spending limit is not `$0`
   and that included minutes are not exhausted.
2. Account Settings → Actions → confirm Actions is enabled at account level.
3. Re-run `.github/workflows/runner-probe.yml` (single job, no dependencies).
   `PROBE COMPLETED SUCCESSFULLY` in its log means allocation has recovered.

Until then, every workflow on every branch reports red for a reason that is not
the code. Do not read it as a test signal. The zero-cost local route
(`scripts/verify-local-ci.sh`) is the substitute evidence, and its BLOCKED
entries are stated as BLOCKED, never as PASS.
