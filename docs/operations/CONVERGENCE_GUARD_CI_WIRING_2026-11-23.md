# Convergence guard CI wiring — 2026-11-23

## Change

The mainline `.github/workflows/schema-drift.yml` listed
`validate_convergence_plan.py` in its path filters but did not execute it.
The fail-closed harness and verifier negative-control script were also absent
from workflow steps. This allowed the convergence checks to remain green by
absence.

On PR #817 branch `openhands/ci-pull-request-trigger-release-branches`:

- Added a read-only `convergence-plan-guards` job.
- Execute the approved-plan validator, convergence guard harness, and verifier
  negative controls.
- Added the two guard scripts and this wiring test to both relevant path filters.
- Aligned `schema-drift.yml` pull-request branches with `ci.yml`: `main`,
  `release/pre-ads-combined`, and `reconcile/pre-ads-final-certification`.
- Restricted the new job token to `contents: read`; it receives no database
  secrets and does not apply migrations or contact production.

## Candidate identity

Implementation and test candidate before this evidence record:

- Commit: `b193d597ccdbdc7997e8c43e42804cfc7ecb66d7`
- Tree: `243d5a513bee39415bdc3819ae30cbc2645861f8`
- Base: main `4c2f8565e3537491b9212b8e4d92f6a255358579`
- PR: https://github.com/akinsify00511-cpu/fabric/pull/817

Files changed by the candidate: `.github/workflows/ci.yml`,
`.github/workflows/schema-drift.yml`,
`tests/test_ci_pull_request_trigger_covers_release_branches.py`, and
`tests/test_schema_drift_convergence_gates.py`.

## Verification boundary

- Isolated Python structural harness: 4/4 cases passed against the fetched
  workflow trigger, path-filter, job-command, and permission sections.
- GitHub run https://github.com/akinsify00511-cpu/fabric/actions/runs/45179560947
  created the `Convergence Plan Fail-Closed Guards` job on this candidate.
  The job had `steps=null`; its log endpoint returned `BlobNotFound`.
  Runner execution is therefore BLOCKED, not PASS or a code-test failure.
- PostgreSQL replay, database SQL tests, and production verification were not
  run. No database credentials were provided to the job.

No mainline change, merge, migration, production write, deployment, runner
allocation, or paid spend was performed.
