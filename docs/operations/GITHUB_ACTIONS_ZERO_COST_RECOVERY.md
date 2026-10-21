# GitHub Actions zero-cost recovery

**Incident:** private-repository GitHub-hosted runners stopped allocating after the included Actions allowance was exhausted.

## Root cause (evidence, not inference)

See `CI_RUNNER_OUTAGE_EVIDENCE_2026-10-08.md`. The account's included allowance reached 2,000/2,000 minutes while the spending limit was $0. Jobs then showed `runner_id=0` and zero steps. A job with zero steps never ran the repository's code, so its red conclusion is not a test result.

The repository-side mitigations already landed:
- Duplicate `free-ci-proof.yml` and `runner-smoke.yml` workflows are manual-only.
- Scheduled production/control-plane backstops were reduced to avoid unnecessary runner burn.
- The schedule burn-budget guard remains enabled.
- Canonical CI, security, UX, and deployment gates have not been marked passed or weakened.

## What repository changes cannot do

Repository changes cannot restore GitHub-hosted minutes before the allowance resets, change account billing, or register a runner. Do not increase the spending limit or purchase an upgrade for this recovery. The intended path is $0 spend.

## Immediate zero-cost runner setup (Windows x64)

The repository now contains a manual-only certification workflow that runs actual typecheck, lint, unit, localization, and production-build checks on the owner-controlled runner. The runner must be registered and online first; it cannot be registered by a repository commit.

1. On a machine you control that can remain powered on and connected, open **Repository → Settings → Actions → Runners → New self-hosted runner**.
2. Select **Windows x64** and follow the exact current commands GitHub shows to download and configure the runner. Registration tokens are short-lived: never paste them into ChatGPT, a ticket, source code, or logs.
3. During runner configuration, add the custom label `avenize-free`. Keep GitHub's default `self-hosted`, `Windows`, and `X64` labels. The workflow deliberately targets all four labels.
4. Install the Node.js version recorded in `.nvmrc` if the workflow's `actions/setup-node` step cannot obtain it. Ensure the machine has enough free disk space for npm dependencies and the build.
5. Run the runner as a dedicated service account with minimal local privileges where practical. Keep the machine updated, do not use it for unrelated workloads, and do not allow untrusted pull-request or fork code to execute on it. The workflow is deliberately `workflow_dispatch`-only.
6. Open **Actions → Avenize Free Self-Hosted Certification → Run workflow** on a trusted revision. The run must allocate a real runner, execute all steps, and finish successfully. A queued job or a job with `runner_id=0` is not evidence of recovery.

## What the certification actually proves

The workflow runs:
- the export authorization RBAC parity contract against canonical `src/lib/permissions.ts` (no secrets or database connection);
- locked dependency installation (`npm ci`);
- TypeScript typecheck;
- lint;
- unit tests;
- localization catalog and formatting gates;
- production build, including the build-time security checks.

This is meaningful zero-cost local CI evidence, but it does not by itself certify PostgreSQL production recovery, production RLS, live Cloudflare routing, deployment promotion, or the real payment lifecycle. Those require their own prerequisites and evidence. Do not merge or promote solely because this runner workflow passes.

## Verification and closure criteria

- [ ] The runner appears online in repository settings with the `avenize-free` label.
- [ ] The manual certification workflow completes with a positive runner allocation and executed steps.
- [ ] Canonical CI's remaining database/RLS, UX, security, and integration gates have separately passed or have explicit, justified blockers.
- [ ] No gate is treated as passed because it was skipped, queued, or had zero steps.
- [ ] Actions usage and the schedule burn-budget guard are rechecked after recovery.
- [ ] Production is independently verified after any separately approved deployment.

Until the runner is registered, online, and the workflow has actually passed, the incident is root-caused and usage-mitigated, but execution recovery remains open. A workflow change alone cannot close this infrastructure blocker.
