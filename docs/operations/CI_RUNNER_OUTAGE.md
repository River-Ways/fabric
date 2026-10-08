# CI Runner Outage — Evidence Report (2026-09-23)

> **Superseded in part — read this first.**
> `CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md` re-measured this outage on
> `runner_id` rather than run conclusions, and two claims below are wrong:
> the onset is **2026-10-03**, not 2026-09-09, and runners were allocating
> normally throughout 2026-10-02 (139 jobs). The account-level conclusion
> stands; the corrected onset shows a threshold crossed during a burst, which
> is what pointed at quota exhaustion. Use the newer report for the evidence.

Status: CONFIRMED — account-level GitHub Actions spending limit set to `$0`.
This document records observed evidence only. No workflow, branch-protection,
check-requirement or application change was made to accommodate it.

## Update 2026-10-07 — cause confirmed, repo-side burn corrected

The owner confirmed the account's Actions spending limit is `$0`. Per GitHub's
documented behaviour, a `$0` spending limit blocks all GitHub-hosted runners
once the included quota is reached ("Members are now blocked from using all
GitHub-hosted runners until ..."; "If your account does not have a valid payment
method on file, usage is blocked once you use up your quota"). This matches the
observed signature exactly: jobs are created, then fail before allocation with
`runner_id=0`, empty `runner_name`, zero steps and no log blob.

Repo-side actions taken (PR #381, commit `049ec0de`):

- `platform-ops-cron.yml` reduced from `*/5 * * * *` (288 billed runs/day) to an
  hourly backstop, with a concurrency guard; the real 5-minute check now runs in
  the database via pg_cron (`supabase/migrations/20260921100000_pg_cron_platform_health_check.sql`).
- Concurrency guards added to the remaining event-driven workflows.
- The earlier identical remediation (commit `5f9f0aec`, 2026-09-21) had never
  been merged to `main`; this PR restores it.

Remaining owner action: raise the Actions spending limit above `$0` (or use a
plan/allowance with available minutes), which GitHub documents as unblocking
workflows immediately. Details for GitHub Support are in
`docs/operations/GITHUB_ACTIONS_ESCALATION_2026-10-07.md`.

## Observed signature

| Field | Value |
|---|---|
| Last successful `ci.yml` run | 2026-09-09T21:31:40Z (`e396a822`) |
| Runs examined | 500+ consecutive failures, 0 successes |
| `runner_id` | `0` on every non-skipped job |
| `runner_name` | empty |
| `runner_group_name` | empty |
| `steps` | `0` |
| Job duration | ~3 seconds (start 13:00:34Z to complete 13:00:37Z) |
| Job log availability | `404 BlobNotFound` — no log blob was ever written |
| Workflow states | 40/40 `active` |
| Scope | `main` pushes, PRs, and unrelated workflows (e.g. `brand-constitution`) |

Skipped jobs report `runner=None`. Assigned jobs would report `runner_id > 0`.
**No job has received a runner since 2026-09-09.** The "3 assigned jobs" seen in
older runs were `runner=None` (skipped), not runner-assigned.

## Root-cause evidence

| Hypothesis | Test | Result |
|---|---|---|
| Platform incident | githubstatus.com unresolved incidents | Not related — open incident is Projects search indexing |
| Workflows disabled | `/actions/workflows` | 40/40 `active` |
| Bad `runs-on` label | Inventory across workflows | Only standard labels (`ubuntu-latest`, `ubuntu-24.04`, `macos-latest`, `macos-14`) |
| Repository disabled/archived | `GET /repos/...` | `archived=false`, `disabled=false` |
| Transient flake | rerun-failed-jobs | Attempt 2 failed identically (`runner_id=0`) |
| Billing/quota | `/users/{u}/settings/billing/actions` | 403 — not readable by this token |
| Actions enablement policy | `/repos/.../actions/permissions` | 403 — requires `Administration` scope |

## Why the token cannot confirm the cause

The token is fine-grained without `Administration` or billing scope
(`x-accepted-oauth-scopes` empty; `allows_permissionless_access=true`). The two
endpoints that would name an account-level billing/quota/policy cause are 403.

## Assessment

Failure occurs **before runner allocation**, with no log blob written. That
combination is consistent with an account-level Actions restriction (spending
limit reached, Actions disabled by policy, or a billing state), and is
inconsistent with a code, workflow-syntax, or label problem.

Minute-consumption estimate for the 30-day window (500 runs sampled, private
repo on a user account, free tier = 2,000 min/month):

- at least 500 job-minutes across workflows
- 19 mobile runs on macOS at a 10x multiplier, roughly 190 billed minutes
- 5 scheduled workflows, one of which (`platform-ops-cron`) runs every 5 minutes

Total is plausibly near or past a monthly ceiling, which supports (but does not
prove) a spending-limit or quota cause.

## Required owner action

The repository side cannot resolve this. Verify in the GitHub UI:

1. **Settings, Billing and plans, Plans and usage** — confirm the Actions
   spending limit is not `$0` and the included-minutes quota is not exhausted.
2. **Account Settings, Actions, General** — confirm Actions is enabled at the
   account level, not only the repository level.
3. If quotas are the cause, either raise the spending limit or reduce burn: the
   every-5-minutes `platform-ops-cron` and the hourly `avenize-control-plane`
   schedules dominate consumption.

No workflow will be disabled or weakened without explicit owner approval. The
schedules are functional, and removing them would silently stop real monitoring.
