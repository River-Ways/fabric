# REA-assisted Avenize readiness audit — source pass 1

Status: **IN PROGRESS — source review only; not a readiness certification**

Date: 2026-10-19  
Repository: `akinsify00511-cpu/fabric`  
Audit approach: inspect Avenize source and release documents; use REA only after approved developer-agent setup is available. No production credentials or customer data used.

## Evidence ledger

| ID | Area | Finding | Status | Evidence / next proof |
|---|---|---|---|---|
| SRC-01 | Scoped data export | `src/pages/DataExport.tsx` uses client-side table queries filtered by `business_id` and capped at 10,000 rows. It inserts a `data_exports` row and marks it completed without storing the scoped result as a server-side artifact; the data is downloaded directly in the browser. This is distinct from the full-business backup path. | **PARTIAL — completeness and audit contract not proven** | Source blob `54735172e0468189e819c891e587a934807deacf`. Confirm whether this path is still intended/accessible in production. Test pagination/completeness, filters, role enforcement, empty/error distinction, and artifact/audit consistency. The cap alone does not prove unauthorized access. |
| SRC-02 | Full-business export authorization | The Edge Function checks caller identity, business membership and `can_export_business_data`, paginates in 1,000-row batches, records skipped tables and fails closed if authorization/table reads fail. However, the dated reconciliation from 2026-10-14 records that `can_export_business_data` returned live `404 / PGRST202`, so the function denied export instead of leaking data. | **BLOCKED / CURRENT LIVE STATE MUST BE RECHECKED** | Source: `supabase/functions/export-business-data/index.ts`; historical live evidence: `docs/operations/ADS_GATE_RECONCILIATION_2026-10-14.md`. Verify the RPC and migration head against current production evidence; do not assume the 2026-10-14 state still holds. Then test owner/admin allowed, staff denied, cross-business denied, failed-table path and signed URL expiry using isolated fixtures. This export is not a proven database restore path. |
| SRC-03 | Paystack webhook | Source validates HMAC-SHA512, verifies the transaction with Paystack, compares requested amount/currency to the ledger, deduplicates event IDs and updates subscription state. | **SOURCE REVIEWED; LIVE NOT VERIFIED** | `supabase/functions/paystack-webhook/index.ts`, blob `ee96d77b26b9ce9ac4be4957ffa04a8813a5787a`. Test duplicate delivery, mismatch, unknown reference, provider timeout, partial database failure and entitlement activation. A controlled real transaction remains a separate gate. |
| SRC-04 | Tenant / membership controls | The identity verification document describes fail-closed active-flag fixes and regression tests, while listing live sign-in, invitation lifecycle and session revocation as blocked pending an approved staging project/mailbox. | **PARTIAL / LIVE BLOCKED** | `docs/security/IDENTITY_MEMBERSHIP_VERIFICATION.md`. Run documented tests and approved staging journeys; do not infer current production status from source notes alone. |
| SRC-05 | Database recovery | The owner action sheet requires a backup that has actually been restored and verified before the approved convergence procedure. | **BLOCKED — owner prerequisite** | `docs/operations/OWNER_ACTION_SHEET_2026-10-16.md`. No database changes until recovery proof and authorized access exist. |
| SRC-06 | CI and delivery | The owner action sheet records Actions jobs failing before runner allocation (`runner=` empty, `steps=0`) and says the Cloudflare promotion path depends on a hosted runner. | **BLOCKED — recheck current owner/account evidence** | Confirm latest run and quota state. Runner allocation failure is not an application test failure. No billing change or deployment-policy bypass. |
| SRC-07 | Advertising gate | `scripts/ads-readiness-gate.mjs` explicitly blocks certification until a real production payment lifecycle and a successful GitHub Actions execution are observed. It also runs a live Cloudflare verifier, which distinguishes an external challenge blocker from repository/configuration failure. | **NO-GO until fresh evidence closes every required gate** | The script itself has not been executed in this environment. `LAUNCH_GATE.md` and `ADS_GATE_RECONCILIATION_2026-10-14.md` contain dated evidence; reconcile against current production state. |

## Next execution sequence (no production writes)

1. Verify the latest main commit and authoritative readiness ledger; label all dated evidence as historical until refreshed.
2. Verify the live export-authorization RPC/migration state before treating full export as available. Then trace the scoped export and full export contracts.
3. Inspect existing tests for authorization, pagination, payment/entitlement, membership/RLS and production smoke checks; run them only in an available approved local/staging environment.
4. Run the repository's `npm run avenize:ads-readiness` in the actual developer environment. Record the full gate JSON and distinguish source failures from external blockers; this environment does not contain a checkout of the private repository, so I have not claimed to run it.
5. Record every check as PASS, FAIL, BLOCKED or NOT VERIFIED with exact test/command, commit and evidence. Skipped or mocked-only checks are not passes.
6. Propose minimal fixes on this branch only when a reproducible defect is established and the current freeze/governance permits it.

## Boundaries

- This is not proof that REA is installed or connected. REA's documented `npx rea-agents setup` changes a developer agent's configuration and must run in the approved environment with proposed changes reviewed. It has not been run here.
- No production writes, deployments, migrations, secrets access, paid services, or billing/settings changes were performed.
- The existing advertising NO-GO and freeze remain in force until the authoritative owner-approved process says otherwise.

## Runtime evidence refresh — 2026-10-19 10:57 UTC

This section supersedes only the earlier *unrefreshed* CI/runner observation; it does not certify the release.

- **Manual self-hosted certification:** [run 39240963635](https://github.com/akinsify00511-cpu/fabric/actions/runs/39240963635), branch `fix/certification-powershell-shell`, commit `7c44c2dc7b11ce42bb586a338604d3ad90e41ad9`. GitHub reports job `certify` allocated to runner ID `21`, name `avenize-windows-free`, with labels `self-hosted`, `Windows`, `X64`, `avenize-free`. At the last observation (10:57 UTC), the job was still `in_progress` at **Set up job**; no test step or successful conclusion was yet available.
- **Hosted CI fallback:** multiple workflow runs on commit `586c32f6d1d1becf63ce71289c410d53b0f1057f` failed within seconds with `runner_id=0` and no executed steps. This is consistent with runner allocation failure, not a demonstrated source-test failure. Refresh account quota and run state before concluding the cause.
- **Diagnosis correction:** the custom `avenize-free` label is present on the runner at this refresh. PR #535, which removed that label based on stale evidence, has been closed unmerged. Do not merge it.
- **Current release implication:** manual certification has started on the owner runner, but remains **NOT VERIFIED** until all required steps complete successfully. Hosted CI availability, database backup/restore proof, live Cloudflare checks, and the controlled Paystack lifecycle remain independent gate requirements.

Next action: monitor run 39240963635 to completion; capture failing step/logs if it fails, or retain the completed successful run as evidence if it passes. Do not change billing, migrate production, or open the advertising gate based on allocation alone.
