# Convergence guard CI wiring

Date: 2026-11-18

## Finding

Migration-safety rehearsal issue #775 identified that the fail-closed convergence controls and verifier negative controls were not invoked by the blocking CI workflow. The scripts existed, but reviewers could not rely on them as pre-merge checks.

## Change

- .github/workflows/ci.yml: add a dedicated Convergence Guards job that runs scripts/test_convergence_guards.sh and scripts/test_verifier_negatives.sh; add the job to the build dependency list so the build gate cannot pass without it.
- scripts/verify-local-ci.sh: run both controls in the zero-cost local route as source-level gates.

Both suites use disposable local fixtures and dummy localhost endpoints. They do not require production credentials or contact production.

## Verification boundary

Source anchors were checked for uniqueness and the changed files were read back from GitHub. A local YAML fragment parse and shell syntax check are pending in this execution record; the full scripts were not executed here. GitHub Actions runner allocation remains blocked (current jobs show runner ID 0 and zero steps). No CI pass is claimed.

No database, production, billing, runner-allocation, deployment, credential, or payment operation was performed.
