# Migration-location guard closeout — 2026-11-19

## Candidate identity

- Branch: `openhands/730-migration-location-guard`
- Code candidate before this evidence note: `181318d19005ae2a3e78d620fe9650aeec8dc3b8`
- Candidate tree: `a79554339a57330a7341d17fe04a60958cb1976f`
- Main parent incorporated: `36f0c4a9c70c779da32d0b8562c86971a23501c7`
- Checker blob: `c0da20bea92a44f0aedd99848564b97d40d762a5`
- Regression-test blob: `24e97d4eb04af0141924ae703b211f40f64b5341`
- Baseline blob: `6bcf4be2a7562563ab10efb1c72389151bb2cf3f`

## Defects closed in this candidate

1. The JSON baseline previously acted as an authorization list: adding a new stray SQL path to it made that path appear approved. The checker now pins the only existing root-level exception in code and requires the JSON evidence list to match it exactly. Missing, malformed, duplicate, expanded, or substituted lists fail closed.
2. The migration consumers use non-recursive top-level `*.sql` globs. The prior guard accepted nested SQL below an allowed directory even though those files were not consumed. The guard now allows SQL only as a direct child of the exact consumer directories.
3. Mixed-case SQL extensions remain rejected because the consumer globs are case-sensitive.

The sole exception remains `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_business_scope.sql`. Its placement is still an owner decision; this guard does not move or apply it.

## Verification actually executed

The exact checker and test file blobs above were materialized in an isolated temporary harness with the pinned baseline. Command:

```bash
python3 -m unittest discover -s tests -v
```

Result: **17 tests passed, 0 failed**.

The harness used the exact committed checker/test blob contents (Git blob SHA verified before execution). It did not constitute a full repository checkout and did not run PostgreSQL or migration application.

A read-only recursive Git tree scan of main tree `0464b60443b082d77c4a7924505638fc4cb5bd82` found 522 SQL files: 521 under the three consumer directories and one known root-level exception; no nested SQL files existed under the allowed directories at that tree.

## CI limitation

The PR's workflow run on the pre-rebase code-identical commit `897db77d2ed13e28a19bc56cf0f91721f2033e77` failed before any step ran. GitHub job metadata reported `runner_id=0` and `steps=[]`. The final rebased candidate `181318d19005ae2a3e78d620fe9650aeec8dc3b8` has not been certified by GitHub Actions in this record.

No PostgreSQL replay, production database operation, migration, deployment, merge, billing change, or payment action was performed.
