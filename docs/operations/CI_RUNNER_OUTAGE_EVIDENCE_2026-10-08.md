# CI Runner Outage — Root-Cause Evidence (2026-10-08)

Status: ROOT CAUSE CONFIRMED — exhausted included allowance.

## Confirmed cause (2026-10-08, from the billing page)

The account is **GitHub Free**: 2,000 included Actions minutes/month on a
private repository, with the spending limit at **$0**. The billing page shows
**2,000 / 2,000 minutes consumed** ($0 billable after included discounts, so no
overage was ever charged).

GitHub's documentation states: *"If your account does not have a valid payment
method on file, usage is blocked once you use up your quota."* Usage being
blocked is exactly the observed failure mode — no runner is allocated, and
every job reports `runner_id=0` with `steps=0`.

This is consistent with the measured onset below (a threshold crossed during
the 2026-10-03 burst), and it supersedes the earlier "no runner since
2026-09-09" claim.

**Included usage resets in ~24 days.** The zero-cost remedies are:

1. **A self-hosted runner.** GitHub documents that Actions usage *"is free for
   self-hosted runners"*. This is the only lane that restores CI immediately at
   zero cost. It was not available (see below) and needs a machine.
2. **Wait for the reset.**
3. **Make the repository public.** Actions is free for standard GitHub-hosted
   runners in public repositories. This is a product/security decision, not a
   repository fix, and is not recommended here.

No repository change can restore runner allocation while the quota is
exhausted. What the repository *can* do is stop exhausting it.

### Self-hosted lane: not usable

Proven three ways, so this is not an assumption:

| Evidence | Result |
|---|---|
| `free-self-hosted-certification.yml` on 2026-10-07 | queued **43.4 min**, `runner_id=0`, `runner_name=''`, **0 steps**, then cancelled |
| Same workflow re-dispatched 2026-10-08 | still `queued`, `runner_id=0`, `runner_name=''`, 0 steps |
| `GET /repos/{r}/actions/runners` | **403** — token cannot list runners |

`runner_name=''` with zero steps means no runner ever picked the job up: no
runner matching `[self-hosted, avenize-free]` is registered or online for this
repository. The token's 403 means registration cannot even be inspected from
here.

### What consumed the allowance

Measured on 2026-10-02, the last full day runners were allocated — 139 jobs,
**275 billed minutes** (GitHub rounds each job up to the nearest whole minute,
so a 0.1-minute job still bills 1):

| Workflow | Jobs | Billed minutes |
|---|---|---|
| CI | 48 | 126 |
| CodeQL | 7 | 34 |
| UX Tests | 15 | 34 |
| Avenize Mobile Native Build | 3 | 12 |
| Avenize Chain Verification | 8 | 10 |
| (12 more) | 58 | 59 |

At that rate the 2,000-minute allowance lasts roughly a week. Two structural
causes:

- **21 workflows run on every push to `main`**, and **7 of them independently
  re-run `npm ci` + typecheck + unit tests** (ci.yml, asal5-security,
  capability-foundation, cloudflare-preview, cloudflare-production,
  free-ci-proof, operationalization).
- **Two workflows ran hourly** (`platform-ops-cron.yml`,
  `avenize-control-plane.yml`) — 48 scheduled runs/day, each doing a full
  `npm ci` plus a production gate. `platform-ops-cron.yml` was previously on
  `*/5 * * * *` (288 runs/day, ~9× the entire monthly allowance).

### Measurement trap (recorded so it is not repeated)

An early calculation produced exactly "2,000 billed minutes" for 2026-10-03 and
looked like a perfect match for the quota. It was an artifact: jobs that fail
*before* runner allocation still carry `started_at`/`completed_at` timestamps,
but they are **not billable** because no runner ran. Only `runner_id > 0` is
billable. Summing apparent durations over unallocated jobs inflates the total
by an order of magnitude and happens to land near the quota. Always filter on
`runner_id`.

## Original onset analysis (still valid)

Status: ROOT CAUSE ESTABLISHED FROM THE REPOSITORY SIDE.
This report replaces the *onset* and *scope* claims in
`CI_RUNNER_OUTAGE.md`. That document's conclusion (account-level Actions
restriction) is not contradicted here — but two of its factual claims are wrong,
and the corrected onset changes what the repository can and cannot do about it.

No workflow, branch-protection, check-requirement or application behaviour was
weakened to accommodate the outage.

## What was tested, and why the earlier claim did not hold

The earlier report states: *"No job has received a runner since 2026-09-09."*
That is false, and it matters, because a wrong onset makes the cause look like a
permanent account state rather than a threshold that was crossed.

A job's **run conclusion** is not evidence that a runner was allocated. A job
that fails before allocation also reports `failure`. The only field that proves
allocation is `runner_id`. Every claim below is based on `runner_id`, not on
conclusions.

### Measured allocation by day (`runner_id > 0` ⇒ a runner actually ran the job)

| Day | Jobs with a runner | Jobs with `runner_id=0` |
|---|---|---|
| 2026-10-02 | **139** | 170 |
| 2026-10-03 | **0** | 1,360 |
| 2026-10-03 → 2026-10-08 | **0** | 1,620 (scanned) |

Runners were allocating normally throughout 2026-10-02, including the last
allocations at `2026-10-02T17:59:11Z`
(`verify`, `runner_id=1000053650`, 16 steps; `codeql`, 9 steps;
`asal5-security`, 14 steps). From `2026-10-03T00:00Z` onward, allocation stopped
completely and has not resumed.

**Corrected onset: between 2026-10-02T17:59:11Z and 2026-10-03T00:00Z.**

This is a threshold being crossed, not a long-standing account state. It is
consistent with the included-minutes quota being exhausted during the
2026-10-03 burst, and then no further allocation because the spending limit is
`$0`.

## The Dependabot contrast — and why it is not a counter-example

Dependabot-triggered runs *do* still receive runners. Verified allocations after
the outage began:

| Run | Date | `runner_id` | Steps | Conclusion |
|---|---|---|---|---|
| `npm_and_yarn in / …` | 2026-10-07T13:11:50Z | 1000061801 | 5 | success |
| `npm_and_yarn in / …` | 2026-10-05T05:24:57Z | 1000059260 | 5 | success |
| `npm_and_yarn in / …` | 2026-10-05T05:24:43Z | 1000059259 | 5 | success |

This initially looks like proof that the account *can* still run jobs, and that
the cause must therefore be repository configuration. It is not. GitHub
documents that running Dependabot on standard GitHub-hosted runners *"does not
count towards your included GitHub Actions minutes"*, and that Dependabot
*"will always run on GitHub Actions, bypassing both Actions policy checks and
disablement at the repository or organization level."*

So Dependabot allocation is expected to survive exactly this failure mode. It is
consistent with the quota/spending-limit cause, and it confirms that GitHub's
runner infrastructure and this repository's workflow syntax are both healthy.

## What the repository side was able to rule out

| Hypothesis | Test | Result |
|---|---|---|
| Workflow syntax error | Parse all 38 workflow files | 0 invalid |
| Bad `runs-on` label | Inventory every `runs-on` | Only standard labels; one intentional `[self-hosted, avenize-free]` |
| Workflows disabled | `GET /actions/workflows` | 57/57 `active` |
| Repository disabled/archived | `GET /repos/…`, GraphQL | `disabled=false`, `archived=false`, `isPrivate=true` |
| Action-allowlist blocking step 1 | Probe workflow with **zero** `uses:` references | Still `runner_id=0`, `steps=0` |
| Fork / PR-permission restrictions | `schedule`-triggered runs | Also `runner_id=0` (no fork possible) |
| Transient flake | Manual re-dispatch | Identical `runner_id=0` |
| Self-hosted fallback available | `free-self-hosted-certification.yml` | Queued 43m28s, never allocated — no such runner is registered |

The zero-`uses:` probe is the decisive repository-side test. It removes actions
allowlisting, action resolution and checkout from the picture entirely. A
workflow containing only `echo` statements, with `permissions: {}`, still failed
to obtain a runner. Nothing in workflow content can cause that.

**Conclusion: no repository-side defect causes the outage.** The failure is
upstream of workflow content, and the corrected onset (a threshold crossed
during a burst) points to account-level quota/spending state.

## Why the token cannot confirm the final step

The available token is a fine-grained PAT without `Administration` or billing
scope. Every endpoint that would name the account state returns 403
`Resource not accessible by integration`:

- `/users/{u}/settings/billing/actions`
- `/repos/{r}/actions/permissions` (GET and PUT)
- `/repos/{r}/actions/permissions/workflow`, `/access`, `/selected-actions`
- `/repos/{r}/actions/runners` and `/actions/runners/registration-token`
- `/repos/{r}/check-runs/{id}` and the GraphQL `statusCheckRollup` field

`GET /repos/{r}/actions/cache/usage` does succeed (HTTP 200), which confirms the
token is valid and scoped to the repository — the 403s are permission scope, not
an auth failure.

The job log endpoint returns `404 BlobNotFound` for every failed job, confirming
no log blob was ever written — consistent with failure before allocation.

## Repository-side mitigation applied

None of these can restore allocation. They reduce burn and make the next
diagnosis fast.

1. **A reproducible probe.** `.github/workflows/runner-probe.yml` is the
   diagnostic used above, kept `workflow_dispatch`-only. It is the fastest way
   to confirm recovery: a single job, no `uses:` references, no secrets.
2. **A diagnostic that names the cause.** `scripts/check-ci-runner-health.mjs`
   reads the same API fields and prints the required account action instead of
   an opaque red badge.
3. **Burn reduction.** The per-push fan-out was measured at up to 18 workflow
   runs for a single push to `main`, with seven workflows each independently
   re-running `npm ci` + typecheck + unit tests.

### An honest limitation of mitigation 2

During a *total* allocation outage the diagnostic cannot run either — it is
itself a CI step, and no step executes when no runner is allocated. So it does
not, by itself, surface the cause in the failing run.

Its real uses are:

- running it locally against the API to confirm the signature;
- detecting a *partial* or throttled state, where some jobs allocate and others
  do not — the case where a red badge genuinely is ambiguous;
- reporting the cause clearly once allocation returns but the repository is
  still in a degraded state.

The only in-band signal during a total outage is the API field itself:
`runner_id=0` with `steps=0`. That is what this report is built on.

## Required owner action (unchanged in substance)

The repository cannot resolve this. In the GitHub UI:

1. **Settings → Billing and plans → Plans and usage.** Confirm the Actions
   spending limit is not `$0` and the included-minutes quota state.
2. **Account Settings → Actions → General.** Confirm Actions is enabled at the
   account level, not only the repository level.
3. Re-run `.github/workflows/runner-probe.yml`. It is a single job with no
   dependencies; if it reports `PROBE COMPLETED SUCCESSFULLY`, allocation has
   recovered and the full CI suite can be re-run.

Do not treat a red CI badge as a code signal while allocation is failing. Every
job in the window reports `runner_id=0` and `steps=0` — the workflow never
executed.

---

## Re-confirmation 2026-10-23 (candidate `c0b323f1`)

The outage persists on the pre-ads certification branch. Every job reports
`runner_id=0` with `steps=0`, so no workflow has executed — the red checks are
not code signals.

| Dispatch | Result |
|---|---|
| `runner-probe.yml` on `fix/pre-ads-strict-tenant-authorization-20261023`, 15:55 | `failure`, `runner_id=0`, `runner_name=''`, **0 steps**, 3 s |
| Same probe, 15:56 | identical |
| `free-self-hosted-certification.yml`, 15:56, revision pinned to `c0b323f1…` | stayed `queued` **> 4 min**, `runner_id=0`, **0 steps**, then cancelled |

All 18 jobs of the `CI` workflow and both jobs of `Avenize Chain Verification` on
this branch report `runner_id=0`, `steps=0`.

### The self-hosted lane is a separate, narrower problem

The self-hosted workflow is worth distinguishing from the hosted-runner outage,
because its history shows it working and then stopping:

| Run | Branch | Runner | Steps | Result |
|---|---|---|---|---|
| 2026-10-20 10:06 | `fix/certification-powershell-shell` | `runner_id=21` | 13 | **success** |
| 2026-10-20 09:41 | `main` | `runner_id=21` | 15 | failure (ran) |
| 2026-10-20 19:51 | `main` | `runner_id=21` | 1 | failure (ran) |
| 2026-10-21 11:03 | `integrate/pre-ads-closure` | — | 0 | no jobs recorded |
| 2026-10-23 08:50 | `main` | `runner_id=0` | 0 | cancelled |
| 2026-10-23 15:56 | this branch | `runner_id=0` | 0 | queued, cancelled |

`runner_id=21` with 13 steps on 2026-10-20 is proof the owner's Windows machine
did register and execute work. The lane has since stopped picking jobs up at all.
That is a different failure from the hosted-runner quota: a self-hosted runner
that is offline, or that is no longer subscribed to the
`[self-hosted, Windows, X64, avenize-free]` label, produces exactly this queued
signature. It cannot be distinguished from repository side, and the owner should
check whether that machine is running and its runner service is started before
the certification lane is relied on.

### Consequence for this release

CI cannot supply the required independent execution evidence while allocation is
failing. The database verification for this candidate was therefore performed
locally instead: a full chain rebuild (`applied=496 failed=0`) plus the 30 suites
`ci.yml` runs, all passing. That is real execution evidence, but it is
self-reported and not a substitute for CI — the owner decision on whether to
accept it, or to wait for allocation to recover, is recorded in the certification
document.
