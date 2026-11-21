# GitHub Actions runner outage — evidence (2026-10-09)

**Classification: BLOCKED EXTERNALLY.** Not a repository defect. Not fixable
from repository configuration. No application code was changed to hide it.

## What is established, and what is not (2026-11-09 re-measurement)

**Established by measurement:** jobs are never allocated a runner. Every job of
every workflow reports `runner_id: 0`, `runner_name: ""`, `steps: 0` and fails
in ~3s. Measured across 60 consecutive runs on 2026-11-09: **0 allocated, 60
zeroed**. A job that ran and failed writes a log blob and increments `steps`;
neither happens here. The self-hosted lane `[self-hosted, Windows, X64,
avenize-free]` queued for 24h and was then cancelled — also `runner_id: 0`,
proving no runner with those labels is registered.

**NOT established:** the *cause*. `runner_id: 0` proves no runner was assigned;
it does **not** by itself prove the cause is an Actions spending limit or quota
exhaustion. That was a hypothesis (a reasonable one, since the token cannot read
billing state), not a demonstrated fact. The endpoints that would confirm or
refute it return `403 Resource not accessible by integration` to the available
token, so the account-level cause is **unconfirmed from this environment**.
Owner confirmation is required. Treat "spending limit" as the leading
hypothesis, not a conclusion.

**Consistency check (2026-11-09):** the repository is **private**
(`gh api repos/akinsify00511-cpu/fabric --jq .visibility` → `private`). On
GitHub Free, standard runners are free/unlimited for *public* repositories,
while *private* repositories draw on the included monthly Actions minutes and
stop allocating once those are exhausted with no payment method. So the
"quota exhausted on a private repo" mechanism is **consistent** with every
symptom observed (accepted-into-queue then zero steps, account-wide, no
repository-side fix). It remains a leading hypothesis, not proof — billing
state is not readable with the available token.

## Update — re-confirmed on the merge commit `14bb243` (PR #414)

The condition is unchanged after the scheduler/relation repair merged. All six
workflows that fired for `14bb243` completed `failure`, and job-level inspection
on the `CI` run (`37958096539`, 17 jobs) shows every job failed before
allocation:

```
gh api repos/akinsify00511-cpu/fabric/actions/runs/37958096539/jobs \
  --jq '.jobs[] | "\(.name) runner=\(.runner_name // "null") steps=\(.steps|length) conclusion=\(.conclusion)"'

Session Lifecycle Contract runner= steps=0 conclusion=failure
Agent Harness            runner= steps=0 conclusion=failure
Edge Functions Type Check runner= steps=0 conclusion=failure
Anti-Slop Release Gate   runner= steps=0 conclusion=failure
Migrations Apply Clean   runner= steps=0 conclusion=failure
Type Check               runner= steps=0 conclusion=failure
Schema Drift Check       runner= steps=0 conclusion=failure
Lint                     runner= steps=0 conclusion=failure
```

Job log for the first job returns `404 BlobNotFound`. The three configuration
endpoints that would identify the account-level cause all return
`403 Resource not accessible by integration` to the available token:

```
gh api repos/akinsify00511-cpu/fabric/actions/permissions                      → 403
gh api repos/akinsify00511-cpu/fabric/actions/permissions/selected-actions     → 403
gh api users/akinsify00511-cpu/settings/billing/actions                        → 403
```

Repository owner type is `User` (not an organization), so there is no
organization-level Actions policy in play. Nothing in the repository controls
runner allocation, and no repository-side change can restore it. Classification
stands: **BLOCKED EXTERNALLY.**

Because CI could not execute, every gate result for `14bb243` was produced by
running the same scripts CI would run, locally, against a real `postgres:15`
instance. Those results are recorded in PR #414; none of them are CI claims.

## Symptom

Every workflow run on every branch completes with `conclusion: failure` in
roughly 3 seconds, with **zero steps executed**.

## Evidence

### 1. Jobs fail before runner allocation

`GET /repos/akinsify00511-cpu/fabric/actions/runs/{run_id}/jobs` on
run `37953464675` (branch `fix/scheduler-context-and-graph-repairs`, commit
`a7b31d6`) — 17 jobs, every one identical in shape:

```
Type Check                     runner=''  steps=0  conclusion=failure
Session Lifecycle Contract     runner=''  steps=0  conclusion=failure
Lint                           runner=''  steps=0  conclusion=failure
UI/UX Constitution             runner=''  steps=0  conclusion=failure
Agent Harness                  runner=''  steps=0  conclusion=failure
Migrations Apply Clean         runner=''  steps=0  conclusion=failure
```

`runner_name: ''` and `runner_id: 0` mean no runner was ever assigned. The
failure happens **before** the job starts, which is why there is no output to
read — not because the job ran and failed.

### 2. No job log exists

`GET /repos/.../actions/jobs/{job_id}/logs` returns:

```
HTTP 404
<Error><Code>BlobNotFound</Code><Message>The specified blob does not exist.
```

A job that executed, even one that failed immediately, writes a log blob.
`BlobNotFound` is the server saying no log was ever produced.

### 3. The account-level cause cannot be read with the available token

```
GET /users/akinsify00511-cpu/settings/billing/actions   → 403 Resource not accessible by integration
GET /repos/akinsify00511-cpu/fabric/actions/permissions → 403 Resource not accessible by integration
```

The fine-grained token in this environment has no billing or administration
scope, so the spending-limit / quota state that would confirm the cause is not
readable from here.

### 4. Runs are not reaching a terminal state instantly any more

Earlier in the same period runs failed in ~3s without queueing. On the latest
push they queued first (`status: queued`) and only later reported failure —
still 0 steps. The queue is reachable; allocation is not.

## What this is not

- **Not workflow syntax.** The same workflow files previously produced green
  runs (e.g. the CI workflow ran `npm run build` successfully for commit
  `2a05ca9` in the 2026-08-27 session). The YAML parses and is unchanged in the
  relevant jobs.
- **Not the workflows being disabled.** All are `active`.
- **Not a code signal.** `conclusion: failure` with `steps: 0` carries no
  information about the commit under test. It must not be read as "the tests
  failed".

## Consequence for this repository

CI cannot be used as evidence while this holds. Every gate reported on
PR #414 is **local execution evidence**:

- fresh `postgres:15` 431-migration replay (431/0)
- `tsc -b --noEmit` exit 0
- `vitest run` 1212 passed / 121 files
- operational E2E 14 legs
- `check_schema_drift.py`, `check_design_constitution.py`,
  `avenize_governance.py` (RELEASE APPROVED, 0 blocking)

This separation is deliberate. A green CI badge is not claimed.

## Owner action

1. **Settings → Billing and plans → Actions** — confirm the spending limit is
   not `$0` and the included-minutes quota is not exhausted.
2. **Account Settings → Actions → General** — confirm Actions is enabled at the
   account level, not only per repository.
3. If both are already correct, this needs GitHub Support: jobs are being
   accepted into the queue and then failing allocation, which is not a state a
   repository can enter or leave on its own.

## Reproduction

```bash
gh api repos/akinsify00511-cpu/fabric/actions/runs/<RUN_ID>/jobs \
  --jq '.jobs[] | "\(.name)\trunner=\(.runner_name // "") steps=\(.steps | length) \(.conclusion)"'
gh api repos/akinsify00511-cpu/fabric/actions/jobs/<JOB_ID>/logs   # → 404 BlobNotFound
```
