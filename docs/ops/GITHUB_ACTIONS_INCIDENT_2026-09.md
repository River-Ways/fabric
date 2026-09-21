# GitHub Actions Incident — 2026-09-13/14 run explosion

Status: root cause identified with evidence. Account-level runner restriction is
still in effect; repo-side causes are addressed by PR #125.

## Symptom

Every workflow except Dependabot fails in ~3s with no runner assigned:

```
runner_name = ""     runner_id = 0     steps = []     conclusion = failure
```

## Confirmed

Facts established directly from the GitHub API and repository contents.

### C1. Runner allocation stopped on 2026-09-14

| date | workflow | runner assigned | steps |
|------------|-----------------------|--------------------------------|-------|
| 2026-09-13 | Avenize Native Mobile | `GitHub Actions 1000016502` | yes |
| 2026-09-14 | Avenize Native Mobile | *(none)* | 0 |
| 2026-09-13 | CI (Lint/Unit/Type) | `GitHub Actions 1000016503+` | yes |
| 2026-09-14 | CI | *(none)* | 0 |
| 2026-09-21 | Standalone Feature | *(none)* | 0 |

Pre-outage runs execute normally (job durations 5s-173s, real runner names). From
2026-09-14 onward jobs report `runner_name: ""`, `started_at == completed_at`
(3-6s), and zero steps.

### C2. Dependabot still receives a runner

`dynamic/dependabot/dependabot-updates` runs on 2026-09-21 show a real runner
and `conclusion: success`, while every normal workflow in the same window is
refused one. Dependabot-triggered runs draw on a separate allowance, so this
isolates the failure to minute/allowance exhaustion at the account level rather
than a broken workflow definition — a YAML fault would refuse Dependabot too.

### C3. Run volume rose ~100x between 2026-09-08 and 2026-09-14

| date | total runs |
|------------|-----------|
| 2026-09-06 | 12 |
| 2026-09-08 | 10 |
| 2026-09-10 | 411 |
| 2026-09-12 | 738 |
| 2026-09-13 | 325 |
| 2026-09-14 | 1899 (API `total_count`) |

### C4. The dominant cost is `mobile-native.yml` on a macOS runner

`mobile-native.yml` declares two jobs: `materialize-native` on `ubuntu-latest`
and `verify-ios` on **`macos-latest`**. On private repositories macOS bills at a
**10x minute multiplier**.

Measured job durations from a pre-outage run (2026-09-13, runner assigned):

```
Materialize and verify Capacitor Android  141s   (ubuntu, 1x)
Verify Capacitor iOS project              173s   (macOS,   10x -> ~28.8 billed min)
```

`mobile-native.yml` has **no `paths:` filter** and triggers on every push to
`main`:

```yaml
on:
  push:
    branches: [main]
  workflow_dispatch:
```

Billed macOS runs per day and estimated billed minutes (~31 per run):

| date | mobile-native billed runs | est. billed minutes |
|------------|--------------------------|--------------------|
| 2026-09-06 | 0 | 0 |
| 2026-09-08 | 0 | 0 |
| 2026-09-10 | 46 | ~1,426 |
| 2026-09-11 | 45 | ~1,395 |
| 2026-09-12 | 97 | ~3,007 |
| 2026-09-13 | 23 | ~713 |
| 2026-09-14 | 0 (already blocked) | 0 |

Cumulative by 2026-09-13: **~6,540 billed minutes** against a **2,000
minute/month** private-repo allowance. The allowance was exhausted on or about
2026-09-13/14, which is when runners stopped being allocated. Each run that
succeeded on 09-13 consumed ~31 billed minutes; each that failed early consumed
almost none.

### C5. The 5-minute cron was NOT the driver

`platform-ops-cron.yml` has declared `cron: '*/5 * * * *'` since **2026-08-18**
(verified at commit `a33a3cae` and every subsequent revision). A `*/5` schedule
would be 288 runs/day, but GitHub actually delivered far fewer:

| date | delivered runs |
|------------|----------------|
| 2026-08-20 | 16 |
| 2026-08-25 | 15 |
| 2026-08-30 | 6 |
| 2026-09-05 | 9 |
| 2026-09-10 | 8 |
| 2026-09-12 | 8 |
| 2026-09-13 | 8 |
| 2026-09-14 | 5 |

Lifetime total: 429 runs. GitHub throttles/drops high-frequency scheduled
workflows. The workflow runs on `ubuntu-latest` at ~1x, so its real cost was
roughly **8-16 billed minutes/day** — under 1% of the observed burn.

**The earlier PR #125 comment attributing the outage to this cron is incorrect**
and has been corrected in this revision.

### C6. Remaining volume: push-to-main fan-out

Exact per-workflow counts for 2026-09-14 (paginated):

| runs | workflow |
|-----:|----------|
| 148 | `operationalization.yml` |
| 147 | `security-launch.yml` |
| 141 | `deploy.yml` |
| 97 | `ci.yml` |
| 94 | `avenize-control-plane.yml` |
| 92 | `ux-tests.yml` |
| 90 | `mobile-native.yml` |
| 68 | `avenize-chain-verification.yml` |
| 54 | `schema-drift.yml` |

~100 commits landed on `main` on 2026-09-14 (API page capped at 100; true count
may be higher). 11 workflows trigger on `push: branches: [main]` with **no path
filter**, so each commit fans out to ~9-11 workflow runs. One representative
commit (`d206aced`) produced **18** runs: 9 `push`, 4 `workflow_run`
(`deploy.yml`), and scheduled overlaps.

### C7. `deploy.yml` was a real file, since deleted

`deploy.yml` appears in run history but not in the current tree. It existed at
commit `3ea5d60b` (confirmed via the contents API with that ref) and was removed
on 2026-09-18 by `b0f70dd5 ops: remove obsolete Vercel production workflow`. Its
triggers were `pull_request` plus a `workflow_run` on `Avenize Control Plane`,
so every control-plane completion re-ran it. It is **not** a ghost workflow, and
it is already gone from `main`.

### C8. 40 workflows registered vs 22 on `main`

`GET /actions/workflows` returns 40 active workflows; `main` contains 22. The
difference is explained by workflows that exist only on feature branches, which
GitHub still registers as active:

| workflow | lives on branch | run count |
|----------------------------------------|-----------------------------------------------|-----------|
| `security.yml` | `security/hardening-mfa-cicd-storage` | 46 |
| `security-hardening.yml` | `security/ai-resistant-hardening` | 83 |
| `codeql.yml` | `security/production-hardening` | 22 |
| `uiux-autofix.yml` | `fix/uiux-production-polish` | 2 |
| `uiux-verify.yml` | `fix/uiux-production-polish-v2` | 10 |
| `uiux-migrate.yml` | `fix/uiux-production-polish-v2` | 2 |
| `one-time-*` (7 workflows) | `chore/enforce-avenize-design-logo-constitution` | 3-31 each |
| `_patch_platform_ops.yml` | `feat/ai-capture-attachments-voice` | 2 |
| `repair-platform-ops-migration.yml` | `feat/ai-capture-attachments-voice` | 1 |
| `one-shot-onboarding-gate.yml` | `fix/onboarding-gate-live` | 1 |
| `r2-ocr-assets.yml` | `ops/move-tesseract-assets-to-r2` | 4 |
| `wire-operational-intelligence-desks.yml` | `feat/operational-intelligence-desks` | 2 |

These consume Actions minutes whenever the branch is pushed. `uiux-autofix.yml`
and `one-time-design-verify.yml` / `one-time-final-migration.yml` hold
`contents: write` and run `git push` (detail in C9).

### C9. Workflows that can write to the repository

| workflow | on `main`? | trigger | writes | recursion guard |
|-----------------------------------|-----------|-----------|--------|-------------------------------------|
| `mobile-native.yml` | yes | push main | commits + `git push origin HEAD:main` | **none** |
| `mobile-native-bootstrap.yml` | yes | push main (paths-filtered) | `git commit`, `git push` | **none** |
| `wire-operational-intelligence-desks.yml` | yes | push | `git commit`, `git push` | **none** |
| `uiux-autofix.yml` | no (branch) | push | commits + push | actor message prefix `chore(ui): apply` |
| `one-time-design-verify.yml` | no (branch) | push | commits + push | **none** |
| `one-time-final-migration.yml` | no (branch) | push | commits + push | **none** |

No bot-authored commits exist on `main` (0 of the last 100) and no bot commits
were created during 2026-09-13/14, so **no push-loop actually fired**. The
missing guards are a latent risk, not the cause of this incident.

### C10. Fan-out mechanism, per workflow

- `push` on every branch commit to `main`: 9-11 workflows, no path filters.
- `pull_request` duplicating the same commit for workflows with both triggers.
- `workflow_run`: `deploy.yml` chained off `Avenize Control Plane` completions.
- `schedule`: 5 workflows, low delivered volume (C5).
- `repository_dispatch`: **not used anywhere in the repository**.
- Dependabot: 17 runs/day, own allowance.

## Probable

Strongly supported, pending confirmation that requires owner access.

1. **The allowance was exhausted by macOS (`mobile-native`) usage.** Volume,
   multiplier, and the exact stop date all line up. Confirmation requires the
   billing page (see Unknown).
2. **Concurrency gaps amplified the burn.** 14 workflows lacked
   `concurrency`, so superseded pushes queued and completed rather than being
   cancelled. This raises total minutes but does not by itself explain the
   macOS total, which is driven by run count.
3. **Dependabot's separate allowance is why it alone still runs.** Strong
   circumstantial support from C2; the mechanism is documented GitHub
   behaviour.

## Unknown

Not determinable with the current token. Each endpoint returns
`403 Resource not accessible by integration`.

- **Consumed minutes and remaining quota, and the current spending limit.**
  `GET /users/{user}/settings/billing/actions` → 403. This is the single fact
  that would convert P1 from Probable to Confirmed.
- **Whether a spending limit is configured, and its value.**
  `GET /users/{user}/settings/billing/premium_request/usage` → 403.
- **Whether the restriction lifts at the monthly reset or requires a limit
  change.**
- **Branch protection / required status checks.**
  `GET /repos/{owner}/{repo}/branches/main/protection` → 403. Relevant to
  whether trigger or path-filter changes interact with required checks.
- **Repository Actions enablement state.**
  `GET /repos/{owner}/{repo}/actions/permissions` → 403.
- **The `security.yml`, `uiux-verify.yml`, `uiux-migrate.yml`, and four
  remaining `one-time-*` definitions** could not be fetched via the contents
  API (404 at their apparent branch refs), so their triggers are unverified.
  Their run history is recorded in C8.

## Methodology note

Run counts use the `total_count` field rather than counting a single page,
because the API returns the newest results first and `created=` does not sort.
An early estimate of "~172 runs/branch" was produced by a jq expression that
divided the de-duplicated array length in the wrong place and was discarded.
All figures in this report come from `total_count` or full pagination.

---

This report was produced by an AI agent (OpenHands) on behalf of the repository
owner.
