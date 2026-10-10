# GitHub Actions zero-cost recovery

**Incident:** private-repository GitHub-hosted runners stopped allocating after the included Actions allowance was exhausted.

## Root cause (evidence, not inference)

See `CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md`. The account's included allowance reached 2,000/2,000 minutes while the spending limit was $0. Jobs then showed `runner_id=0` and zero steps. A job with zero steps never ran the repository's code, so its red conclusion is not a test result.

The trigger was excessive runner demand:
- the former five-minute platform workflow could start 288 runs/day;
- multiple workflows independently ran dependency installation, type checking, or unit tests on the same push;
- scheduled production gates duplicated checks already run by database/edge cron or push/PR events.

## What repository changes can and cannot do

Repository changes cannot restore GitHub-hosted minutes before the allowance resets, change account billing, or register a runner. Do not increase the spending limit for this recovery: the intended path is $0 spend.

This change reduces avoidable usage:
- `free-ci-proof.yml` and `runner-smoke.yml` are manual-only diagnostics instead of duplicating checks on every push to `main`;
- the live control-plane sweep and platform-ops Actions backstop are daily; frequent health monitoring remains in database `pg_cron`;
- the normal CI, UX, security, and deployment gates are not weakened or marked successful.

## Immediate zero-cost runner path

A self-hosted runner must be installed and online on a machine you control. It is not possible to register it from a repository commit: GitHub generates a short-lived registration token in the repository settings, and the runner must remain online to execute jobs.

1. Open **Repository → Settings → Actions → Runners → New self-hosted runner**.
2. Choose Linux x64 on a dedicated Ubuntu machine (or Ubuntu under WSL2 on a machine that stays powered on). Follow the exact commands GitHub displays for the current runner release; do not reuse an old token or paste it into a commit/chat.
3. Add the custom label `avenize-free`. Install Node.js matching `.nvmrc`, Python 3.12, Deno v2, PostgreSQL client, Docker Engine (needed by jobs using service containers), and Playwright browser dependencies as required by the workflows.
4. Keep the runner service running and online. Do not use this machine for unrelated workloads. Do not expose the runner to untrusted fork pull requests; a self-hosted runner executes repository code with the machine's privileges.
5. Run **Actions → Avenize Free Self-Hosted Certification → Run workflow**. It must complete with real steps and a positive runner ID. This certifies only the runner smoke lane, not the full CI or production state.
6. Once the runner is online, migrate appropriate Linux CI jobs to an explicitly labelled self-hosted lane in a separate reviewed change. Keep live production promotion manual and do not change billing or security policy to force a green status.

## Verification and closure criteria

- [ ] GitHub Actions allocates a runner (`runner_id > 0`) and logs contain executed steps.
- [ ] Canonical CI typecheck, lint, unit, database/RLS, UI constitution, and localization gates complete.
- [ ] UX desktop/mobile and Lighthouse workflows complete.
- [ ] No job is considered passed solely because a workflow is skipped, queued, or has zero steps.
- [ ] Recheck Actions usage after recovery; keep schedule budget guard enabled.
- [ ] Verify production separately after any approved deployment.

Until these criteria are met, the incident is root-caused and mitigated in workflow scheduling, but execution recovery and release certification remain open.
