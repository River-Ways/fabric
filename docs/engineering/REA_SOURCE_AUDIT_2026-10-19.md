# REA-assisted Avenize readiness audit — source pass 1

Status: **IN PROGRESS — source review only; not a readiness certification**

Date: 2026-10-19  
Repository: `akinsify00511-cpu/fabric`  
Audit approach: inspect Avenize source and current release documents; use REA only after approved developer-agent setup is available. No production credentials or customer data used.

## Evidence ledger

| ID | Area | Finding | Status | Evidence / next proof |
|---|---|---|---|---|
| SRC-01 | Scoped data export | `src/pages/DataExport.tsx` directly selects scoped business tables with `.eq('business_id', staff.business_id)`, and `.limit(10000)`. Legacy downloads refetch client-side. The UI inserts an export row and then marks it completed, but this code path does not persist the fetched file to server storage. | **FAIL — export completeness/contract** | Source inspected at `src/pages/DataExport.tsx` (blob `54735172e0468189e819c891e587a934807deacf`). Build tests for export authorization, pagination/completeness, filter enforcement, empty/error distinction, and downloaded artifact consistency. Confirm whether this path is reachable in current production. |
| SRC-02 | Full-business export | `entityType === 'all'` invokes `export-business-data` with explicit `businessId`, expects `data.ok`, and opens `download_url` when returned. | **NOT VERIFIED** | Trace the Edge Function's membership/role checks, storage policy, signed URL expiry, row pagination, error handling and audit trail. Test with two isolated businesses using fixtures; never use customer data. |
| SRC-03 | Paystack webhook | Source validates HMAC-SHA512 signature, verifies the transaction with Paystack, compares requested amount/currency against the ledger, deduplicates event IDs, and attempts subscription upsert. | **SOURCE REVIEWED; LIVE NOT VERIFIED** | File: `supabase/functions/paystack-webhook/index.ts` (blob `ee96d77b26b9ce9ac4be4957ffa04a8813a5787a`). Test duplicate delivery, amount/currency mismatch, unknown reference, provider timeout, database write failure after payment settlement, and entitlement activation. A real controlled transaction remains a separate mandatory gate. |
| SRC-04 | Tenant / membership controls | Existing verification document describes fail-closed active-flag handling and regression tests, but explicitly lists live sign-in, invitation lifecycle and session revocation as blocked pending a configured staging project/mailbox. | **PARTIAL / LIVE BLOCKED** | File: `docs/security/IDENTITY_MEMBERSHIP_VERIFICATION.md`. Run the documented tests and approved staging journeys; do not infer production status from source notes alone. |
| SRC-05 | Database recovery | Owner action sheet requires a backup that has actually been restored and verified before the approved convergence procedure. | **BLOCKED — owner prerequisite** | File: `docs/operations/OWNER_ACTION_SHEET_2026-10-16.md`. No database changes until recovery proof and authorized access exist. |
| SRC-06 | CI and delivery | Owner action sheet records Actions jobs failing before runner allocation (`runner=` empty, `steps=0`) and states the Cloudflare promotion path depends on a hosted runner. | **BLOCKED — owner/account prerequisite** | Recheck current run evidence. Do not treat runner allocation failure as an application test failure, change billing, or bypass deployment policy. |
| SRC-07 | Advertising gate | `LAUNCH_GATE.md` marks a real Paystack transaction and live auth matrix as outstanding and records a production delivery/reachability blocker. | **NO-GO until fresh evidence closes every required gate** | `LAUNCH_GATE.md` has dated historical evidence; refresh against the current authoritative ledger and live environment before making a final release decision. |

## Immediate next actions (no production writes)

1. Trace and test the scoped export path and `export-business-data` authorization/completeness contract.
2. Inspect existing tests for export, payment, membership/RLS and production smoke checks; run only checks supported by the current environment.
3. Reconcile conflicting or dated readiness documents against the newest authoritative ledger and current deployment evidence.
4. Record each check as PASS, FAIL, BLOCKED or NOT VERIFIED, with command/test, commit, and evidence. A skipped test is not a pass.
5. Prepare minimal code fixes on this branch/PR only when a concrete defect is reproducible and repository freeze policy permits it.

## Boundaries

- This is not proof that REA is installed or connected. REA's documented setup (`npx rea-agents setup`) changes a developer agent's configuration and must be run in that approved environment, with proposed changes reviewed. It has not been run here.
- No production writes, deployments, migrations, secrets access, paid services, or billing/settings changes were performed.
- The existing advertising NO-GO and freeze remain in force until the authoritative owner-approved process says otherwise.
