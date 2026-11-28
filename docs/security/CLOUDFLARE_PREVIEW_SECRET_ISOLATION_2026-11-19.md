# Cloudflare preview secret isolation — 2026-11-19

## Candidate identity

- Branch: `release/ads-gate-integrated-candidate-20261117`
- Workflow implementation commit: `a4d1dc471bee9534066b6fe993804e05c249a316`
- Workflow implementation tree: `0083db7db134e7a76b526d77eed3883ea43c29e7`
- Workflow blob: `23cb00c07822508d95181335140a215b09d7f141`
- Static guard blob: `e3ba4710a5b8959ffa59acda097aecc2ec7bea1b`

## Risk removed

The previous PR-preview workflow checked out the pull-request head, installed and built that code, and then ran a Cloudflare deployment step with `CLOUDFLARE_API_TOKEN` and account credentials in the same pull-request workflow. It also passed preview Supabase configuration into the PR build. This violated the rule that untrusted PR code must not receive deployment credentials.

The workflow is now split:

- `pull_request` runs typecheck, lint, unit tests, CSP static checks, a secret-isolation guard, and a non-deploying build with public CI fixture values only. It has read-only repository permissions and no secret-bearing environment.
- Preview deployment is a separate `workflow_dispatch` job, requires the literal `PREVIEW`, runs only when dispatched from `main`, and checks out trusted `main`.
- Legacy preview cleanup checks out trusted `main` rather than PR source.
- No `pull_request_target` trigger is used.

The new `scripts/check_cloudflare_preview_workflow.mjs` guard is run inside the secret-free PR validation job and fails if PR validation references Cloudflare or preview Supabase secrets, if it can deploy, or if the trusted/manual conditions are removed.

## Verification actually performed

- Exact workflow and guard file Git blob hashes were independently checked against the repository blobs.
- The exact workflow was parsed with PyYAML in a local container; jobs parsed as `pr-validation`, `trusted-preview-deploy`, and `cleanup`.
- The exact guard was executed with Node against the exact workflow file: **16 PASS, 0 FAIL**.
- No Cloudflare preview or production deployment was executed, and no Cloudflare or Supabase secret was read.

GitHub Actions run `44524765142` for the workflow implementation head was infrastructure-blocked; its runner/job metadata must be checked before treating any result as a code failure or pass. The local static result is not a replacement for full CI.

## Scope

This changes only the non-production candidate branch. Production Worker `fabric`, Vercel-disabled policy, production workflows, and deployed routes were not changed.
