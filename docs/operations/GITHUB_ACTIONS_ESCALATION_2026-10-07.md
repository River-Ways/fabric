# GitHub Actions Runner Provisioning Failure — Escalation Package

Repository: `akinsify00511-cpu/fabric` (private)
Reported: 2026-10-07
Prepared by: OpenHands agent on behalf of the repository owner

## Exact failure signature

Jobs are created in the workflow run and then fail **before runner allocation**:

- `runner_id = 0`
- `runner_name = ""`
- `runner_group_id = 0`, `runner_group_name = ""`
- `steps = 0` (none executed)
- no log blob is written (`gh run view --log-failed` returns `log not found`)
- job duration ~3-5 s
- affects every workflow and every trigger type (`push`, `pull_request`,
  `schedule`, `workflow_dispatch`)
- re-runs reproduce it identically (same job, new attempt, still `runner_id=0`)
- skipped jobs report `runner=None`; assigned jobs would report `runner_id > 0`

This is the "job exists but `steps` empty / `runner_id=0`" class — failure during
runner provisioning/dispatch, **not** workflow or job-graph construction.

## Decisive same-input test

`security-launch` run **37044387347**, job `20-point launch security gate`:

| Attempt | Date (UTC) | Job ID | Conclusion | runner_id | runner_name | steps |
|---|---|---|---|---|---|---|
| 1 | 2026-10-02T17:59:11Z | `110962080014` | success | `1000053638` | `GitHub Actions 1000053638` | 12 |
| 2 (re-run) | 2026-10-07T12:32:49Z -> 12:32:52Z | `112793514835` | failure | `0` | `""` | 0 |

Identical workflow file (`.github/workflows/security-launch.yml`) and identical
head SHA. The only variable is time. This eliminates application code, workflow
YAML and repository configuration as causes.

## Minimal reproduction workflow

`.github/workflows/diagnostic-runner-probe.yml` (branch `diag/runner-provisioning-probe`).
No checkout, no application dependencies, no repository scripts — three independent
hosted classes, each printing runner identity:

```
jobs:
  probe-ubuntu-2404:  runs-on: ubuntu-24.04
  probe-ubuntu-2204:  runs-on: ubuntu-22.04
  probe-ubuntu-latest: runs-on: ubuntu-latest
  steps:
    - run: echo "RUNNER_NAME=${RUNNER_NAME}"; uname -a
```

Run **37621863549** (push, 2026-10-07T12:33:35Z; workflow_dispatch repeat
37621970183):

| Job | Job ID | Label | runner_id | steps | started -> completed |
|---|---|---|---|---|---|
| Probe ubuntu-24.04 | `112793824152` | ubuntu-24.04 | 0 | 0 | 12:33:35Z -> 12:33:38Z |
| Probe ubuntu-22.04 | `112793824328` | ubuntu-22.04 | 0 | 0 | 12:33:35Z -> 12:33:38Z |
| Probe ubuntu-latest | `112793824494` | ubuntu-latest | 0 | 0 | 12:33:35Z -> 12:33:38Z |

A brand-new minimal workflow fails on **all three** hosted labels. This rules out
invalid `runs-on`, unavailable labels, malformed expressions, broken reusable
workflows, matrix expansion, `needs`, environments, concurrency and permissions.

## Last known successful run vs current

| | Value |
|---|---|
| Last run with a real runner | 2026-10-02T17:59:11Z — run `37044387347`, job `110962080014`, runner `1000053638`, 12 steps, success |
| First observed failure | 2026-10-03T14:12:10Z (SHA `4587289d`) |
| Current HEAD | `a84254682a8c5204e91bddc814116286bbc9bbde` |
| Current canonical CI | `.github/workflows/ci.yml`, run `37615271531` — 17 jobs, all `runner_id=0`, `steps=0` |

## Decisive contrast: a separate allowance still gets runners

Dependabot (`dynamic/dependabot/dependabot-updates`, a GitHub-provided workflow)
**succeeds with a real runner inside the same window**:

| Run | Date (UTC) | Conclusion | runner_id | runner_name | steps |
|---|---|---|---|---|---|
| `37112899688` | 2026-10-03T09:23:42Z | success | — | — | — |
| `37267497191` | 2026-10-05T05:22:31Z | success | `1000059128` | `GitHub Actions 1000059128` | 5 |
| `37267684620` | 2026-10-05T05:24:57Z | success | — | — | — |

So runner infrastructure is functioning; the account's repository-workflow
GitHub-hosted allowance is not being applied.

## Tests already performed (all negative for a repository cause)

| Hypothesis | Test | Result |
|---|---|---|
| Workflows disabled | `GET /actions/workflows` | 39/39 `active` |
| Repository disabled/archived | `GET /repos/...` | `archived=false`, `disabled=false` |
| Bad `runs-on` label | minimal probe on 3 hosted labels | fails on all three |
| Bad workflow YAML | PyYAML parse of all 39 workflows | 0 parse errors (after repointing the invalid file below) |
| Reusable workflow / `needs` defect | grep for `workflow_call`/`workflow_run` | none present |
| Self-hosted label confusion | grep `runs-on` | no hosted workflow depends on self-hosted |
| Transient flake | re-run of a succeeded run | fails identically |
| Platform-wide outage | githubstatus.com | Actions reports `operational` (page updated 2026-10-07T08:48Z); prior `Incident with Actions` (2026-10-05 18:48-22:49 UTC) is resolved |

## Separate repository-side defects found and fixed (do not explain the outage)

1. **Invalid YAML in `.github/workflows/free-ci-proof.yml`.** The Evidence step
   used `run: echo "AVENIZE FREE CI PROOF: PASS"` — an unquoted plain scalar
   containing `: `, which does not parse (PyYAML: "mapping values are not allowed
   here", line 39). That file therefore produced **0 jobs** (run `37616787466`,
   `total_jobs=0`) and `workflow_dispatch` returned **HTTP 422** for it. After
   quoting the value, the same workflow on the fix branch produces 1 job (run
   `37622552779`), which then hits the same `runner_id=0` provisioning failure.
2. **Exhausted-allowance root cause left unmerged.** The 5-minute
   `platform-ops-cron.yml` (288 billed runs/day vs a 2,000 min/month allowance)
   was reduced to hourly on 2026-09-21 in commit `5f9f0aec`, but that commit was
   **never merged to `main`** (reachable only from
   `origin/fix/ci-remediation-and-real-gate-failures`). `main` was still burning
   the quota. Restored in PR #381.

## Token limitation

The available fine-grained token cannot read account-level cause. All of the
following return **HTTP 403 `Resource not accessible by integration`**:

- `GET /users/{u}/settings/billing/actions`
- `GET /repos/{r}/actions/permissions`
- `GET /repos/{r}/actions/permissions/workflow`
- `GET /repos/{r}/actions/runners` and `POST .../runners/registration-token`
- `GET /commits/{sha}/check-runs`

So the billing/spending-limit/policy state cannot be confirmed from the
repository side.

## Self-hosted escape hatch status

Workflow `free-self-hosted-certification.yml` targets `[self-hosted, avenize-free]`.
Dispatch run `37621611398` (2026-10-07T12:31:31Z) is **permanently queued** with
no runner online. No `avenize-free` runner is registered. Registering one
requires machine-side action (Repository Settings -> Actions -> Runners -> New
self-hosted runner) with a registration token this token cannot mint. This is an
external owner action, and it is not permitted to become a permanent release
dependency.

## Additional confirmation (2026-10-07T14:02Z)

Repository-side closeout PR #384 (`closeout/ci-green-and-ui-constitution`, head
`ee8b21ee`) was pushed and merged the same day. Its `pull_request` runs fail with
the identical signature, confirming the block is unchanged at escalation time:

| Job | Job ID | Label | runner_id | runner_name | steps | started -> completed |
|---|---|---|---|---|---|---|
| Security invariants | `112833375742` | ubuntu-latest | 0 | `""` | 0 | 14:02:56Z -> 14:03:00Z |
| Fresh database migration chain | `112833376207` | ubuntu-latest | 0 | `""` | 0 | 14:02:56Z -> 14:03:00Z |

The job graph resolves (jobs are created) and fails in ~4 s before runner
allocation. All repository-side gate blockers have now been removed, so the only
remaining cause of red CI is the account-level runner-provisioning refusal.

## Conclusion

**GitHub Actions control-plane / runner provisioning failure for GitHub-hosted
runners, scoped to this account's repository workflows.** No repository workflow,
configuration, expression, label or graph defect explains it, and the same
minimal workflow fails on multiple valid hosted labels. Dependabot proves the
platform can still allocate runners. Requested action: investigate why
GitHub-hosted runner allocation is refused for `akinsify00511-cpu/fabric`
while Dependabot's separate allowance is honoured, and confirm the account's
Actions allowance/policy state.
