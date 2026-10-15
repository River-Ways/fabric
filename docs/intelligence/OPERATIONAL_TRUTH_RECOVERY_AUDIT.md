# Operational Truth & Recovery Audit — Pre-Ads

**Status:** ACTIVE — investigation and evidence reconciliation required  
**Decision:** NO-GO for paid ads until the existing release gates are evidenced  
**Scope:** Current web release, organization workflows, durable business records, recovery, customer activation and operational support  
**Cost constraint:** Use existing/free tooling; no new paid dependencies or spend  
**Safety:** No destructive production tests, no live customer charges, no weakened auth/RLS, no direct pushes to `main`

## Why this audit exists

Avenize's pre-ads gate has covered feature behavior, security, deployment and payment readiness in separate workstreams. This audit asks whether a real business can depend on the combined system when records conflict, ownership changes, operations partially fail, or an administrator/employee loses access.

It is not a declaration that the risks below are defects. Each item must be classified using current evidence as **VERIFIED PASS**, **CONFIRMED DEFECT**, **UNVERIFIED**, **EXTERNAL BLOCKER**, or **ACCEPTED LIMITATION**.

## Baseline reconciliation (2026-10-15)

Repository review of `AGENTS.md`, `MASTER_CLOSURE_CHECKLIST.md`, `docs/intelligence/PRE_ADS_CLOSEOUT_EXECUTION.md`, `LAUNCH_GATE.md`, and `docs/BUSINESS_OWNER_PRODUCT_GAP_AUDIT.md` found that the written evidence snapshots need refresh before they can serve as the current status.

The closeout issue is [#462](https://github.com/akinsify00511-cpu/fabric/issues/462).

### Existing PRs mapped to this audit

The following PRs are now closed and marked merged by GitHub. This proves source integration only; it does **not** prove that tests ran, migrations were applied in production, or the live journey passed.

| PR | Existing concern | Audit handling |
|---|---|---|
| [#458](https://github.com/akinsify00511-cpu/fabric/pull/458) | Public document-signing token grants, expiry and state transitions | Reuse its regression coverage; verify current main, executable database tests, and production migration/function grants separately. |
| [#459](https://github.com/akinsify00511-cpu/fabric/pull/459) | Recovery scheduling for stale email events | Verify schedule/secret configuration and a safe recovery probe; do not infer live scheduling from the migration alone. |
| [#460](https://github.com/akinsify00511-cpu/fabric/pull/460) | Client CREATE grants on public schema | Verify current ACLs and regression evidence without weakening intended client permissions. |
| [#461](https://github.com/akinsify00511-cpu/fabric/pull/461) | Missing exchange rates silently treated as 1 | Verify fail-closed behavior and live rate configuration; never seed guessed exchange rates. |
| [#467](https://github.com/akinsify00511-cpu/fabric/pull/467) | Payment-excluded local verification mode | Use the pre-payment gate first; keep payment-specific production proof last as directed. |
| [#469](https://github.com/akinsify00511-cpu/fabric/pull/469) | Checkout plan choice lost through login/OAuth/MFA/onboarding | Reuse regression tests and verify the actual browser return path. |
| [#470](https://github.com/akinsify00511-cpu/fabric/pull/470) | Attendance action breaks on duplicate daily rows/query errors | Reuse tests; verify unknown state disables actions and offers retry. |
| [#471](https://github.com/akinsify00511-cpu/fabric/pull/471) | SSO provider lookup failed on valid organization slug | Verify migration and public response contract on the deployed database. |
| [#472](https://github.com/akinsify00511-cpu/fabric/pull/472) | Unknown plan URL displayed a fallback but submitted invalid plan | Reuse the fail-closed pricing contract and browser journey. |
| [#473](https://github.com/akinsify00511-cpu/fabric/pull/473) | Earlier closeout evidence ledger | Supersede stale snapshots with current evidence; do not treat this documentation PR as runtime proof. |
| [#474](https://github.com/akinsify00511-cpu/fabric/pull/474) | Discovery/infrastructure gates incorrectly relied on legacy Vercel config | Verify Cloudflare Worker route behavior and nested static-page artifacts. |

The following design work remains separate from operational certification:
- [#478](https://github.com/akinsify00511-cpu/fabric/pull/478) — cohesive public and in-app design system (open/draft at audit time).
- [#483](https://github.com/akinsify00511-cpu/fabric/pull/483) — homepage/pricing redesign (open at audit time).
- [#494](https://github.com/akinsify00511-cpu/fabric/pull/494) — static marketing-page design shell (open at audit time).

These must not be represented as deployed or visually verified until the relevant build and desktop/mobile browser evidence exists.

## Required scenarios and acceptance evidence

| ID | Scenario | Acceptance evidence | Initial status |
|---|---|---|---|
| OT-01 | Business truth and reporting | Trace important dashboard/report totals to canonical source rows; verify tenant scoping, definitions, filters and exports. | UNVERIFIED |
| OT-02 | Ownership, handoff and staff departure | Prove unassigned work, stalled approvals, reassignment, deactivation, ownership transfer and last-admin recovery behave safely. | UNVERIFIED |
| OT-03 | Auditability and correction | Prove critical changes identify the actor and corrections preserve required history; test unauthorized audit-history modification. | UNVERIFIED |
| OT-04 | Partial failure and retry | Interrupt save/upload/notification flows; verify honest pending/success/failure states, durable writes and safe idempotent retry. | UNVERIFIED |
| OT-05 | Concurrent changes | Exercise simultaneous edits/approvals and repeated requests; no silent lost update or duplicate business effect. | UNVERIFIED |
| OT-06 | Tenant boundary under failure | Attempt direct cross-tenant reads/writes, exports, file access and background-job effects with negative controls. | UNVERIFIED |
| OT-07 | Payment-to-entitlement consistency | Verify event → provider verification → ledger → subscription → entitlement → return destination and attribution. Real provider transaction remains last and requires owner-authorized controlled proof. | BLOCKED / payment-last |
| OT-08 | Restore and incident response | Record backup scope/freshness and perform an authorized restore drill in a safe environment; verify runbook, incident owner and rollback. | UNVERIFIED |
| OT-09 | Cold-customer activation | Fresh account → organization → invite teammate → create real record → complete useful workflow; refresh/re-login and confirm persistence. | UNVERIFIED |
| OT-10 | Data lifecycle and support | Compare privacy/support claims to actual export, retention, deletion, incident communication and customer recovery behavior. | UNVERIFIED |
| OT-11 | Production contract | Confirm deployed commit, current migration inventory, Cloudflare routes, OAuth/PKCE, robots/sitemap and authenticated browser journeys. | EXTERNAL BLOCKER until live evidence is available |
| OT-12 | Evidence integrity | Each closure cites tested commit, exact command/scenario, raw result, environment, timestamp and relevant artifact. Include negative controls and isolated fixtures. | ACTIVE REQUIREMENT |

## Method

1. Reconcile the current `main` commit, current open PRs, current migration inventory and latest closeout ledger. Historical snapshots are not current status.
2. Map each scenario to existing source, tests, SQL regressions, workflows and production evidence before adding tests. Reuse valid evidence and avoid duplicate tickets.
3. Isolate fixtures; prove negative controls fail when the relevant guard/fix is removed where feasible. Do not allow residue from previous runs to satisfy assertions.
4. Run source/unit/build/database/browser gates in the actual repository checkout. Use the payment-excluded pre-ads route; do not accidentally run the payment E2E suite early.
5. For confirmed defects, use isolated branches and PRs with bounded fixes and regression coverage. Do not merge unexecuted source changes merely because hosted CI is unavailable.
6. Where GitHub Actions fails before runner allocation, record it as an infrastructure blocker, not a test pass or application failure. Use an authorized zero-cost local/self-hosted route if available; otherwise leave the gate blocked.
7. Do not write to production, apply migrations, alter secrets, or initiate real charges without authorized access and the approved release procedure.
8. For production checks, record evidence of the actual deployed commit and observed behavior. A merged migration or source test is not live verification.

## Closeout format

For each scenario, record:
- Status: VERIFIED PASS / CONFIRMED DEFECT / UNVERIFIED / EXTERNAL BLOCKER / ACCEPTED LIMITATION
- Severity and customer/business impact
- Current-main commit tested
- Reproduction steps and negative control
- Exact command or live action and raw output/artifact
- Fix PR/commit and regression coverage
- Production deployment and live verification evidence, if applicable
- Owner and exact next action

## Ads decision rule

Keep paid ads **NO-GO** while a relevant P0/P1 defect remains or a required production gate lacks evidence. Do not require speculative perfection: separate genuine launch blockers from lower-risk improvements that can follow launch. Do not mark a gate closed because a PR merged, a workflow is configured, or a checklist was reviewed.
