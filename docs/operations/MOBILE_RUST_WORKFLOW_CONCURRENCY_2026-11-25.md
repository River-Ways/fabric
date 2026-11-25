# Rust workflow concurrency isolation — 2026-11-25

## Candidate identity

- PR: [#727 — Mobile shared-core contract](https://github.com/akinsify00511-cpu/fabric/pull/727)
- Branch: `work/rust-mobile-shared-core-foundation`
- Base: `work/rust-gpui-workspace-surfaces-clean-base-20261115`
- Base SHA: `8bcf94357dbabc4489e141b2c9c0f1c46e58288d`
- Code commit: `f382ccc2727ac9a56c89feb7ace1b742ad78ad2e`
- Code tree: `c548dcdf1f96fd837f2d5936c48eaddc7730fa55`
- Test-file commit: `178c62f31b115b9ae4578bc9cc9b391ae0c7b8cd`

## Finding and correction

The Rust workflow concurrency group had an extra literal backslash immediately before the GitHub ref expression. The backslash is not part of GitHub's documented dynamic concurrency-group form. It has been removed so the workflow uses the canonical per-ref expression:

```yaml
group: avenize-rust-core-${{ github.ref }}
```

A workflow regression test was added and wired into the `rust-core` job before Rust toolchain installation. It asserts the exact expression and rejects the stray backslash. This proves the checked-in workflow spelling; it does not independently prove GitHub's runtime evaluation because the job did not execute.

## Files changed

- `.github/workflows/rust-core.yml`
- `tests/test_rust_core_workflow_concurrency.py`

## Verification actually executed

- `python3 tests/test_rust_core_workflow_concurrency.py -v`: **1/1 passed** against the exact workflow and test contents fetched back from the branch.
- `python3 -m py_compile tests/test_rust_core_workflow_concurrency.py`: **passed**.
- PyYAML `BaseLoader` parse of the exact workflow plus assertions for `concurrency.group` and both job IDs: **passed**.
- GitHub read-back confirms the workflow blob and test blob on the branch.
- The code commit and tree were read from the Git data API.

## CI execution boundary

The exact code-head Rust Core run is [45613442107](https://github.com/akinsify00511-cpu/fabric/actions/runs/45613442107). Its `Core Format, Clippy and Tests` job (139202623402) concluded failure with an empty step list; the log endpoint returned `BlobNotFound`. The GPUI desktop job was skipped by its owner-only manual-dispatch condition.

No Rust formatter, Clippy, Cargo unit test, native binding generation, Android build, iOS build or device test is claimed as passed. The GitHub result is a pre-step execution failure, not a source-test result.

## Remaining mobile gate

PR #727 still establishes a tested Rust value contract, not generated native bindings. Its body explicitly defers UniFFI 0.32.2 until the Rust dependency graph and lockfile can be generated reproducibly and Swift/Kotlin compatibility can be verified. The environment used for this run has no Cargo/Rust toolchain and cannot resolve external package hosts. Do not hand-author generated bindings or guess a Cargo.lock. Next step is to provision a permitted, free Rust toolchain environment and complete actual UniFFI generation plus Kotlin/Swift API tests.
