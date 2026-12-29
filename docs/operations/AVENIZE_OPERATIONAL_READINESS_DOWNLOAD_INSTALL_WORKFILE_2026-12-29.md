# Avenize Operational Readiness — Download / Install / Integrate Workfile
Date: 2026-12-29
Control repository: River-Ways/fabric
Control register: docs/operations/MASTER_WORKSTREAM_EXECUTION_REGISTER_2026-12-29.md
Master integration: integration/avenize-master-workstream-20261228
Related control PR: #1164
Workfile PR: #1205

## Mission

Move Avenize from a collection of implemented modules to a dependable operating platform for real businesses. Ads Gate is one certification lane inside this broader operational-readiness programme; it is not a substitute for customer, business, financial, support, data-integrity or reliability readiness.

## Non-negotiable execution method

For every work package:

1. Discover the actual Avenize baseline (source, migrations, live schema/policies where safe, routes, APIs, RPCs, tests, deployment configuration).
2. Pinpoint the exact capability gap or defect. Record symptom, root cause, technical location, consequence, and whether the cause is confirmed or still a hypothesis.
3. Benchmark mature external implementations only where a concrete gap exists. Check source, maintenance, licence, security, dependencies, compatibility and operating cost.
4. Download only the relevant implementation or dependency. Inspect it; do not import an entire product or duplicate an existing Avenize subsystem.
5. Map every adopted element to its Avenize destination: file/module, migration/table, RPC/API, route/component, event, test and operational owner.
6. Install/adapt on an isolated source branch. Pin versions and preserve lockfiles. Prefer append-only/forward-only database changes.
7. Integrate related changes through the controlled master branch. Preserve source PRs; never blindly merge a large branch or rewrite history.
8. Verify exact commit: focused tests, adversarial/negative tests, migration replay, integration tests, build and regression. Prior-head evidence does not certify a newer head.
9. Obtain independent validation for security, payments, tenant boundaries and release-critical controls.
10. Close only with commit SHA, exact test/run IDs, results, reviewer evidence, remaining dependencies and release impact.

## Status vocabulary

DISCOVERED -> GAP CONFIRMED -> ACQUISITION SELECTED -> DOWNLOADED/INSPECTED -> IMPLEMENTED -> INTEGRATED -> VERIFIED -> INDEPENDENTLY VALIDATED -> CERTIFIED -> RELEASED.

A stage may be marked NOT APPLICABLE with a reason. Never skip a stage or convert BLOCKED/SKIPPED into PASS.

## Ordered programme and acceptance criteria

### OR-01 — Database authorization, tenant isolation and privileged operations [P0]
Known baseline evidence:
- Production staff_self_update policy permits authenticated staff to update role and business_id; live staff table had no protective trigger (reported in #1164 read-only production audit).
- Broad permissive tenant RLS policies were identified on announcements, audit logs, expense claims, leave requests/balances and analytics events.
- public.link_entities missing JWT role claim could produce SQL NULL in the service-role test and skip a PL/pgSQL membership guard. A fail-closed COALESCE fix and adversarial tests exist in #1206; the long-named migration is already present on the master integration branch according to the 2026-12-29 register. Do not duplicate it.
- Public booking/table ACL hardening and staff identity/invitation guards have related source PRs #1171 and #1166; reconcile dependencies and exact-head evidence.
Work:
- Re-read current master branch migrations, policies, functions, triggers and generated contract manifests.
- Read-only inspect production effective policies/grants and function ACLs; classify each mismatch.
- Implement forward-only correction for staff role/business reassignment, preserving authorized admin/service workflows.
- Review each tenant policy for permissive-policy OR semantics, USING and WITH CHECK, SELECT prerequisites, and business membership.
- Review SECURITY DEFINER owner, fixed search_path, EXECUTE grants, authorization checks and exposure.
Acceptance:
- Adversarial two-business tests for SELECT/INSERT/UPDATE/DELETE, nested records, exports, storage, role escalation, business reassignment, inactive members and anonymous callers.
- Positive controls for authorized owner/manager, internal trigger/cron and explicit service-role callers.
- Fresh migration replay, exact-head CI, effective ACL/policy inspection and independent security review.
Safety: no production migration, policy or grant change during this workfile phase.

### OR-02 — Authentication and owner-led business onboarding [P0]
Discover signup, email verification, login/logout, password recovery/PKCE, session lifecycle, business creation, workspace initialization, first-use guidance and account recovery.
Acceptance: clean disposable user completes registration through a created business workspace; duplicate, expired, revoked and cross-tenant cases fail safely; no manual River Ways setup is required.

### OR-03 — Staff, roles, invitations and approvals [P0]
Map staff identity, invitation expiry/acceptance, role assignment, employment lifecycle, leave and approval workflows.
Acceptance: authorized invitation and role lifecycle works; staff cannot self-elevate or reassign tenant; River Ways platform-admin remains restricted to authorized River Ways personnel.

### OR-04 — Core business module lifecycles [P0]
Inventory actual modules and distinguish shipped, partial, gated, unavailable and unsupported capabilities. For each applicable module prove Create -> Read -> Update -> Process/Approve -> Audit -> Report. Prioritize CRM/customers, sales/orders, finance/expenses, tasks/projects, staff/attendance/leave and inventory where supported.
Acceptance: complete end-to-end journeys on disposable tenant data; cross-module references reconcile; no fake/demo data used as customer evidence.

### OR-05 — Payments, subscriptions and entitlements [P0]
Map Paystack/Paddle initiation, raw-body signature verification, provider event identity, atomic payment ledger, idempotency, amount/currency checks, subscription lifecycle and module entitlements.
Acceptance: provider sandbox/live-approved test evidence for valid and invalid signatures, duplicate/out-of-order callbacks, amount mismatch, failed payment, renewal, cancellation and expiry. Reconcile provider, ledger, subscription and entitlements. Do not initiate real payments without explicit approval.

### OR-06 — Notifications and communications [P1]
Map email, in-app, realtime and scheduled notifications to event producers, recipient authorization, delivery provider and retry/dead-letter handling.
Acceptance: correct recipient, tenant isolation, delivery result, retry behavior, user preferences and auditable status for critical events.

### OR-07 — Customer operations and River Ways platform administration [P1]
Map customer lookup, support ownership/escalation, account status, subscription visibility, incident communication and privileged administrative actions.
Acceptance: authorized River Ways support can investigate without customer privilege leakage; every privileged action is authorized and audited.

### OR-08 — Data integrity, reporting, audit and recovery [P1]
Map schema drift, referential integrity, event ordering/idempotency, currencies/timezones, reports, audit trail, backups and restoration.
Known production drift: leave_requests, leave_balances and expense_claims columns differ from frontend expectations; repository migrations 20260819020000, 20260819060000 and 20260903150000 were reported absent from production ledger. The older 20260903150000 definitions must not be replayed wholesale over hardened production functions.
Acceptance: forward-only reconciliation plan, report-to-ledger checks, restore drill evidence, audit completeness and zero unclassified production drift.

### OR-09 — Monitoring, resilience and performance [P1]
Map error reporting, logs, uptime, background jobs, provider outages, retry behavior, database capacity, performance and incident response.
Acceptance: synthetic failure tests, alert delivery, recovery/rollback runbook and measured critical journey performance.

### OR-10 — Mobile, responsive UX and accessibility [P1]
Map core journeys on small screens, slower networks, keyboard and assistive technology; inspect empty/error/loading states and preservation of safe form input.
Acceptance: owner and staff journeys pass on supported mobile/desktop viewports with accessibility and usability evidence.

### OR-11 — Legal, privacy and customer trust [P1]
Verify legal contracting identity, terms, privacy, data retention/export/deletion, consent, incident response, subscription/cancellation/refund disclosures. Until separate Avenize legal entity documentation exists, accurately reflect River Ways Enterprise trading as Avenize.
Acceptance: approved legal/privacy documents and operational procedures; no claim that Avenize is a separate incorporated entity absent evidence.

### OR-12 — Deployment, Ads Gate and release certification [P0 release lane]
Keep Vercel Free/Hobby. Preview only, isolated Supabase credentials, no automatic production alias. Ads Gate requires current integrated candidate, consent/network tests, GTM container identity/tag proof, verified payment/conversion evidence, human browser session, CSP/security evidence and independent review.
Acceptance: exact-head CI, migration/security tests, valid Preview artifact, real browser journey, provider-backed transaction evidence, independent review and explicit production-cutover approval.

## First execution queue

1. Refresh current heads and exact workflow state for #1164, #1206, #1205, #1166 and #1171. Preserve all branches and PRs.
2. Reconcile the already-present link_entities fix and E2E/control-plane safety changes into the master integration branch without duplicate migrations or blind PR merge.
3. Inspect the current master branch staff identity migration/policy and its tests; design the forward-only production remediation only after current source and read-only production state agree.
4. Build the tenant RLS / SECURITY DEFINER / ACL inventory and adversarial test matrix.
5. Refresh generated contract/governance artifacts through their deterministic generator; review the diff before commit.
6. Run exact-head clean migration replay, targeted authorization tests and complete CI.
7. Continue OR-02 through OR-12 in dependency order; do not start broad feature acquisition before confirming Avenize does not already implement the capability.

## Evidence record template

For every item record:
- ID and priority:
- Symptom:
- Root cause (CONFIRMED / HYPOTHESIS / UNKNOWN):
- Source location (file, function, table, policy, RPC, route, workflow):
- Production evidence (read-only reference and timestamp):
- External reference/source and licence:
- Downloaded component/version and security review:
- Avenize destination mapping:
- Corrective change and commit:
- Automated tests and exact run/job IDs:
- Independent reviewer/evidence:
- Remaining dependencies/risks:
- Status and closure decision:

## Safety boundaries

- Preserve source branches and PRs; no blind merge, force-push or history rewrite.
- No production database migration, RLS/ACL mutation, customer-data mutation, real payment, secret disclosure/rotation, DNS/domain change, production deployment or paid Vercel upgrade as part of this workfile.
- Never use production customer data as disposable test fixtures. Reusable configured E2E accounts are read-only; writes/cleanup only against newly provisioned disposable identities and businesses.
- No production credentials in Preview; no service-role key in browser bundles.
- Do not weaken Cloudflare, consent, security gates or CI to obtain green status.
- Keep production release NO-GO until all required evidence and explicit cutover approval exist.


### 2026-12-29 — OR-05 payment-to-entitlement schema conflict discovered and corrected in source PR

Confirmed failure on integration exact head `d5365cc007b1ef07741c015d4505a1d59cc38887`:
- CI Migrations Apply Clean job `162722184660` in run `52588105432` failed in `tests/database/22_atomic_provider_payment_settlement_runtime.sql:153`.
- `settle_provider_payment()` activated a subscription; trigger `sync_entitlement_from_subscription()` then inserted into `business_entitlements(business_id, plan, features, updated_at)` and failed because legacy scalar `business_entitlements.feature` was NOT NULL: `null value in column "feature" ... violates not-null constraint`.
- Root cause: historical duplicate/incompatible table declarations: canonical one-row-per-business plan + JSONB feature map versus legacy per-feature table declaration with scalar `feature NOT NULL`. The canonical access model reads `features` JSONB; scalar `feature` is a legacy compatibility column and cannot be mandatory for canonical subscription activation.

Correction opened in draft PR #1207: https://github.com/River-Ways/fabric/pull/1207
- Branch `fix/payment-entitlement-schema-contract-20261229`; latest head `11f32213078eb1afb72b9af339559b4d83f2e037`.
- Append-only migration `20261229220000_canonical_business_entitlements_schema.sql` removes NOT NULL from the legacy scalar column if present, preserves its values, and documents the canonical JSONB model. Column comment is guarded for schema variants.
- Runtime test now asserts canonical JSONB feature map, nullable legacy scalar column, and a unique one-row-per-business key before testing payment settlement.
- CI-generated contract artifacts were recovered from Schema Drift artifact `18172943957`. The regenerated `production_contract.json` and `rpc-manifest.json` were applied to the source branch and their Git blob SHAs match the generated artifact exactly: `34c6680bd90dc88226c31f8b7872ab1b62c5ba0e` and `770c23d405d25dfde81c527e0c8bd2d89175a41e`. This addresses the known stale-manifest failure on the base candidate; exact-head generator gate still must pass.
- Validation remains pending: no Actions run has yet been returned for the latest #1207 head; Vercel Preview is pending/building. Do not mark the fix verified until clean migration replay and the full runtime settlement matrix pass.
- No production database, payment, customer data, secrets, DNS or production deployment changed.
