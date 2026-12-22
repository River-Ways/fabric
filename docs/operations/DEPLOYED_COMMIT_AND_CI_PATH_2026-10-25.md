# Deployed-Commit Identification and CI/Deploy Path Findings

**Date:** 2026-10-25 · read-only probes, 0 production writes

The directive requires the deployed commit be identified, not assumed. This
records what was measured, including a finding that changes how the deployment
blocker should be understood.

---

## 1. The deployed frontend IS `main`

`main` at the time of measurement: `19ab766c`.

Method: build `origin/main`, fetch the live bundle, normalize the two things that
legitimately differ between two builds of the same source, then compare.

| Normalized | Why it must be normalized |
| --- | --- |
| chunk hashes (`index-*.js`, `Login-*.js`, …) | depend on build-time env values |
| build-time env injection (`VITE_SUPABASE_URL`, publishable key) | the local build has no env; production has them |

```text
>>> IDENTICAL after normalizing chunk hashes + build-env injection: True
    lengths: 374797 == 374797
```

The lazy `Login` chunk is byte-identical to the `main` build after the same
normalization. So the served application code is `main`.

**Caveat, stated honestly:** this is content-level equality, not a signed
provenance record. It proves the deployed *source* is `main`; it does not prove
`main` was the branch ref deployed, and it cannot distinguish two commits whose
frontend source is identical. It is strong evidence, not a deployment attestation.

### Why the deployed hash differs from a local build

Production serves `index-CEYPXjZy.js`; a local build of `main` produces
`index-BYtsfddJ.js`. That is **not** drift. The bundle inlines
`VITE_SUPABASE_URL` and the publishable key at build time, which changes content
and therefore the content hash. Confirmed by reading the difference: the only
material delta is the env injection site.

## 2. FINDING — `cloudflare-production.yml` has never succeeded

```text
runs on cloudflare-production.yml: {failure: 38, cancelled: 1, skipped: 1}
runs on cloudflare-preview.yml:    {failure: 40}
successes, any workflow, last 200 runs: 0
```

The only production-promotion workflow has **0 successes in 38 attempts**, and
its failure is the runner outage (`runner_name: ""`, `steps: 0` — before
allocation). The repository therefore cannot have deployed production through it.

Production is nonetheless live and current with `main`. The consistent
explanation is a **Cloudflare Workers git integration** (dashboard-configured;
`wrangler.jsonc` carries no build/deploy command, which is where such a command
would live if the repo drove the build). That path builds from the repository on
push, independently of GitHub Actions.

### Consequence for the documentation

Several documents and the owner action sheet describe promotion as an
owner-authorized manual `workflow_dispatch` "PROMOTE" run. That workflow has never
succeeded and, while the runner outage holds, cannot. Recording it as the
production path is misleading: the real path appears to be the Cloudflare git
integration. This should be corrected once the operator confirms the dashboard
configuration — it is not correctable from the repository alone, because the
integration is not declared in the repo.

## 3. CL-64 — runner allocation, still blocked

Re-measured today on this branch:

| Run | Head | Result |
| --- | --- | --- |
| 40210268207 | `ba8ec945` | `runner=""`, `steps=0`, failure |
| 40210268202 | `ba8ec945` | `runner=""`, `steps=0`, failure |
| 40210208150 | `49460b76` | failure |

Runs now sit in `queued` before failing, which differs from the earlier
immediate-failure pattern, but the outcome is unchanged: **no runner is ever
allocated**, so no step executes and no check is a test result.

The token cannot read the account state: `/users/.../settings/billing/actions`
and `/repos/.../actions/permissions` both return **403 Resource not accessible by
integration**, and `/actions/runners` returns 403. So the allowance cannot be
confirmed from here; only that allocation fails.

## 4. Credentials

All absent in this environment:

`SUPABASE_DB_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_ACCESS_TOKEN`,
`PAYSTACK_SECRET_KEY`, `RESEND_API_KEY`, `CLOUDFLARE_API_TOKEN`,
`CLOUDFLARE_ACCOUNT_ID`, `VERCEL_TOKEN`, `VITE_SUPABASE_URL`.

## 5. What remains, precisely

| Item | State | Blocker |
| --- | --- | --- |
| CL-12 apply to production | **BLOCKED** | `SUPABASE_DB_URL` + verified restorable backup |
| Column / confidentiality probes | **BLOCKED** | `SUPABASE_SERVICE_ROLE_KEY` |
| Authenticated payment E2E | **BLOCKED** | live settlement function absent + test account |
| CL-64 CI execution | **BLOCKED** | account-level Actions allowance |
| Deployed commit | **IDENTIFIED** | `main`, by content equality |
| Deployment path | **PARTLY UNKNOWN** | appears to be Cloudflare git integration; confirm in dashboard |

Nothing in this list is closable from the repository. The CL-12 remediation
itself is prepared, validated, and rehearsed (see
`CL12_REHEARSAL_EVIDENCE_2026-10-25.md`).
