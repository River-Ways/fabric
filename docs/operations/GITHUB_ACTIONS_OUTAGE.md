# GitHub Actions outage — diagnosis and remediation

Status: runners still withheld at the account level; repo-side consumption
reduced so the budget can recover.

## Symptom

Every workflow except Dependabot fails within ~2-3 seconds with no runner:

```
runner_name = ""     runner_id = 0     steps = []
conclusion  = failure
```

## Evidence trail

Sampled runs across the account (GitHub API):

| date | sampled job | runner assigned | steps |
|-----------|--------------------------------|-------------------------|-------|
| 2026-09-13 | `health-check` | `GitHub Actions 1000016525` | 5 |
| 2026-09-14 | `schema-drift` | *(none)* | 0 |
| 2026-09-15 | — | *(none)* | 0 |
| 2026-09-17 | `Unified contract…` | *(none)* | 0 |
| 2026-09-19 | `Brand Constitution` | *(none)* | 0 |
| 2026-09-21 | `Standalone Feature Registry` | *(none)* | 0 |

Runner allocation stopped **2026-09-14**.

Decisive discriminator: `Dependabot Updates` runs *still receive a runner*
(`GitHub Actions 1000030392`, 5 steps) and **succeed**. Dependabot-triggered
runs draw on a separate minute allowance. A runner being available for
Dependabot but withheld from every normal workflow is the signature of an
exhausted Actions minute allowance, not a broken workflow definition — if the
YAML were at fault, Dependabot runs would not get a runner either.

## Why the allowance was exhausted

Daily run totals for the repository:

| date | total runs |
|------------|-----------|
| 2026-09-06 | 12 |
| 2026-09-08 | 10 |
| 2026-09-10 | 411 |
| 2026-09-12 | 738 |
| 2026-09-14 | 1899 |
| 2026-09-20 | 963 |

Volume rose from ~10/day to ~1,900/day within four days. Two compounding causes:

1. **Commit volume.** ~190 commits landed on `main` between 2026-09-13 and
   2026-09-14, each triggering the full workflow fan-out.
2. **No concurrency guards.** 14 of 22 workflows declared no `concurrency`
   block, so superseded pushes queued and every one ran to completion rather
   than being cancelled. Three workflows additionally fired on both `push` and
   `pull_request` for the same commit, billing it twice.

A private repository on the GitHub Free plan includes 2,000 Actions
minutes/month. At the observed rate that budget is consumed in well under a
day. Note the currently-checked-in `platform-ops-cron.yml` was set to
`*/5 * * * *` (288 runs/day) — introduced 2026-09-19, i.e. *after* the outage
began, so it is an aggravating factor rather than the original trigger.

## Remediation (repo-side, this change)

- The 5-minute platform health check moves into `pg_cron` via `pg_net`
  (`20260921100000_pg_cron_platform_health_check.sql`). It keeps the same
  cadence at zero Actions cost, following the existing 051/052/092 pattern, and
  no-ops cleanly where `pg_cron`/`pg_net` are unavailable.
- `platform-ops-cron.yml` drops to hourly as an out-of-band backstop.
- `concurrency: cancel-in-progress` added to the 14 workflows that lacked it.
- `brand-constitution`, `operationalization`, and `standalone-feature-gate` no
  longer fire on feature-branch `push`, where `pull_request` already covers the
  commit.

## Remaining account-level action (requires the account owner)

Runners are still withheld, which confirms the limit is enforced at the account
level. From the repository we cannot read or change it: every billing and
Actions-permissions endpoint returns `403 Resource not accessible by
integration` for the current token.

Owner steps:

1. Check **Settings → Billing → Actions** for consumed minutes and the
   spending limit. If the 2,000-minute allowance is exhausted, either wait for
   the monthly reset or raise the spending limit.
2. Set **Settings → Actions → General → Workflow permissions** and confirm
   Actions is enabled.
3. If the limit persists, re-run a single workflow via `workflow_dispatch` to
   confirm whether runners are allocating again.
4. Consider whether the Free plan's private-repo allowance is appropriate for
   this repository's commit volume.

## Note on stale workflows

`GET /repos/.../actions/workflows` lists 39 active workflows, but only 22 exist
on `main`. The extra 17 are not present on `main` yet GitHub still reports them
as active, among them auto-fixing and self-labelled one-time workflows
(`uiux-autofix`, `uiux-verify`, `uiux-migrate`, `one-time-*`, `security.yml`,
`codeql.yml`, `deploy.yml`, `_patch_platform_ops.yml`,
`repair-platform-ops-migration.yml`, `r2-ocr-assets.yml`).

Notably `uiux-autofix` is named as an auto-fixer. A workflow that pushes
changes on a schedule or on workflow events can re-trigger workflows, which
would compound run volume. These files are not reachable through the contents
API (`404` at `ref=main`), so their definitions could not be read from here.
Recommend auditing them from the repository's Actions tab: confirm which refs
they originate from, and disable anything no longer needed.
