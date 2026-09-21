# GitHub Actions Governance

Repository: `akinsify00511-cpu/fabric`

This policy exists because Actions minutes are a metered, finite resource on a
private repository, and an unbounded trigger model exhausted them on
2026-09-13/14 and stopped all CI. See
`docs/ops/GITHUB_ACTIONS_INCIDENT_2026-09.md` for the incident evidence.

The goal is not to run fewer checks. It is to run each check **once per change,
at the right time, with the right runner**, and to keep operational polling off
a metered CI system entirely.

## 1. Trigger policy

Every workflow must be justifiable against these questions:

- Why does it run?
- What event triggers it?
- Expected frequency?
- Expected execution duration?
- Which runner, and what is the billed multiplier?

Rules:

1. **Scope `push` to `main`** (or an explicit short list). An unscoped
   `push:` fires for every branch in the repository, including feature branches,
   Dependabot branches, and one-off maintenance branches.
2. **Do not combine `push` and `pull_request` for the same branch.** A PR from a
   branch in this repository produces both events for the same commit and bills
   the work twice. Pick one:
   - `pull_request` for anything that gates a merge;
   - `push` for anything that must run on the default branch after merge.
3. **Prefer `paths:` filters** for workflows that only care about part of the
   tree. `mobile/**`, `android/**`, `ios/**`, `supabase/**` are existing
   examples. Do not add a filter that would skip a required production
   deployment or security check.
4. **`workflow_run` chains must be justified** and must not form a cycle. A
   `workflow_run` trigger re-runs work that the upstream workflow usually
   already did.

## 2. Concurrency policy

Every workflow that can run more than once concurrently must declare
concurrency scoped to that workflow:

```yaml
concurrency:
  group: <workflow-name>-${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
```

Rules:

1. **Never use one global group.** A single shared group serialises unrelated
   workflows and blocks independent work.
2. Include `github.workflow` and `github.ref` (or the PR number) so groups are
   per-workflow and per-ref.
3. `cancel-in-progress: true` is correct for superseded pushes. It is **not**
   correct for a workflow whose partial completion has side effects — release,
   publish, or deploy workflows must set `cancel-in-progress: false` and rely on
   the group alone.
4. Deploy/release workflows should additionally guard with an `environment:` or
   an explicit lock so a cancelled run cannot leave a half-applied release.

## 3. Scheduled workflow policy

1. **No high-frequency GitHub Actions schedule.** Anything tighter than hourly
   requires an explicit justification recorded in the workflow file, and should
   normally be rejected.
2. **Operational polling belongs outside Actions.** Supabase `pg_cron` +
   `pg_net` already runs the platform schedules (`avenize-platform-alerts` every
   3 minutes, the `avenize-*` jobs in migrations 051/052/073/092/096). Use that
   path for health checks, alert evaluation, and other periodic operational
   work.
3. **Note that GitHub throttles frequent schedules anyway.** `platform-ops-cron.yml`
   declared `*/5 * * * *` and was delivered only 5-16 runs/day. A schedule
   tighter than hourly buys unpredictability, not frequency.
4. Scheduled workflows are a *backstop*. They must tolerate being late, being
   skipped, and running concurrently with the real mechanism.

## 4. Automation-writing policy

Any workflow that writes to the repository must have all of:

1. **Explicit least-privilege permissions.** `contents: write` only where
   genuinely needed; never rely on the default token scope.
2. **Recursion protection.** At minimum one of:
   - `[skip ci]` / `[skip actions]` in the commit message;
   - an `if:` guard on the commit message prefix;
   - an actor/branch filter that excludes the bot's own pushes.
   The `uiux-autofix.yml` prefix guard (`!startsWith(... 'chore(ui): apply')`)
   is the pattern to follow.
3. **Branch restriction.** Never push directly to `main` from automation unless
   the workflow is specifically a materialisation job whose output is a build
   artifact. Prefer opening a PR.
4. **Auditability.** The commit must identify the workflow
   (`github-actions[bot]` or an explicit automation identity) and the workflow
   must log what it changed.

Current status: `mobile-native.yml`, `mobile-native-bootstrap.yml`, and
`wire-operational-intelligence-desks.yml` commit and push with **no recursion
guard**. No loop has fired to date (no bot commits on `main`), but this is a
latent risk and should be closed.

## 5. One-time workflow policy

One-time workflows (`one-time-*`, `one-shot-*`, `_patch_*`, `repair-*`) must:

1. Be clearly named with a one-time prefix.
2. Prefer `workflow_dispatch` over `push`. A one-time migration must not fire
   automatically on every push to its branch.
3. Be removed or disabled once complete.
4. Be documented with what they did and when they were retired.

Seven `one-time-*` workflows remain registered from
`chore/enforce-avenize-design-logo-constitution`, plus `_patch_platform_ops.yml`,
`repair-platform-ops-migration.yml`, `one-shot-onboarding-gate.yml`, and
`uiux-*`. These consume minutes whenever their branch is pushed and should be
retired now that they have served their purpose.

## 6. Runner cost policy

Billed multipliers on a private repository:

| runner | multiplier |
|--------|-----------|
| `ubuntu-latest` | 1x |
| `windows-latest` | 2x |
| `macos-latest` | **10x** |

Rules:

1. **A 10x runner must earn its place on every run.** `mobile-native.yml`
   currently runs a full macOS iOS build on every push to `main` with no
   `paths:` filter — roughly 29 billed minutes per run. It must be filtered to
   `android/**`, `ios/**`, `package.json`, `package-lock.json`,
   `capacitor.config.ts` (matching `mobile-native-build.yml`).
2. Prefer `ubuntu-latest`. Reach for macOS only when the job genuinely requires
   Xcode.
3. Cost per workflow should be roughly: run count x job duration x multiplier.
   Estimate it before adding a trigger.

## 7. Review checklist for a new or changed workflow

- [ ] `push` scoped to `main` (or an explicit branch list)
- [ ] No `push` + `pull_request` duplication for the same commit
- [ ] `paths:` filter where the workflow only concerns part of the tree
- [ ] `concurrency` with a per-workflow group and a deliberate
      `cancel-in-progress`
- [ ] No schedule tighter than hourly without written justification
- [ ] `permissions:` set explicitly and minimised
- [ ] Recursion guard present if the workflow commits or pushes
- [ ] Runner choice justified; macOS only where Xcode is required
- [ ] Estimated daily run count and billed minutes recorded in the PR

---

This document was produced by an AI agent (OpenHands) on behalf of the
repository owner.
