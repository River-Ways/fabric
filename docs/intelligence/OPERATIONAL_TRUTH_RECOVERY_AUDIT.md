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


## Global-perspective closure plan — 2026-10-15

This section turns the broader product-perspective review into implementation work. It is a **work queue**, not a claim that these capabilities are absent. For each row, inspect current main and live-safe evidence before deciding whether to fix code, add regression coverage, or accept a documented limitation.

| ID | Perspective | Required implementation-level proof | Initial status |
|---|---|---|---|
| GP-01 | Organization authority and tenant boundaries | Member/role/org/entity matrix for every sensitive action; org-admin lifecycle; last-admin protection; invitation acceptance/revocation; cross-tenant negative controls at API/RLS and UI. | UNVERIFIED |
| GP-02 | End-to-end business lifecycle | Trace lead/opportunity → quote/commitment → delivery/project → invoice/receipt → margin/reporting; every transition persists, emits the right event, updates relationships and is replay-safe. | UNVERIFIED |
| GP-03 | Cross-team handoffs and decision rights | Each approval/task/request has one accountable owner, permitted next actor, due/escalation behavior, rejection/rework path and safe reassignment. | UNVERIFIED |
| GP-04 | Financial and operational truth | Report figures reconcile to canonical rows and explicit definitions; currencies/FX snapshots, rounding, filters, timezone boundaries and exports preserve meaning. | UNVERIFIED |
| GP-05 | Failure and recovery | Save/upload/notification/webhook/automation failures show honest state; retries are idempotent; partial success is recoverable; duplicate and concurrent actions have no double effect. | UNVERIFIED |
| GP-06 | Human continuity | Departure/deactivation, leave, ownership transfer and role change preserve history and reassign open work without granting excess access. | UNVERIFIED |
| GP-07 | External participants | Customer/supplier/contractor/applicant portals expose only scoped records and provide complete invitation, expiry, revocation and support paths. | UNVERIFIED |
| GP-08 | Global and multi-entity operations | No assumed home currency/timezone/entity; test cross-currency reporting, entity-level access, consolidated totals, locale formatting, date boundaries and missing-rate failure. | UNVERIFIED |
| GP-09 | AI/automation authority | Every agent/job executes with explicit tenant, actor/service identity, scoped permissions, approval requirements, idempotency and audit trail; no browser-supplied authority is trusted. | UNVERIFIED |
| GP-10 | Historical truth and correction | Effective time and recorded time are distinguishable where needed; corrections preserve audit history; past reports do not silently rewrite without a documented policy. | UNVERIFIED |
| GP-11 | Customer trust and first value | A fresh customer can create an organization, invite a teammate, complete one useful workflow, recover after refresh/re-login, get help, export data and understand account closure. | UNVERIFIED |
| GP-12 | Business value and feedback | Acquisition, conversion, delivery, cost, retention and cash metrics have defined source data and owner; avoid claiming causal ROI without evidence. | UNVERIFIED |

### Execution order and stop conditions

1. Start with **GP-01** and **GP-02** because a correct-looking UI cannot compensate for wrong authority or a broken business lifecycle.
2. Map each acceptance criterion to current source files, SQL migrations/RLS policies, existing tests and live evidence. Reuse existing coverage; do not create duplicate test suites without checking the repository first.
3. Run isolated, repeatable negative controls: a non-member is denied; an ordinary member cannot perform admin-only actions; a deactivated user cannot act; an authorized org admin can safely manage membership; an internal service event can complete its intended path but anonymous callers cannot impersonate it.
4. For each lifecycle journey, begin with clean fixtures and assert the full persisted chain: actor/tenant → authorized state transition → canonical record → event → relationship → downstream financial/operational effect → audit/activity → report/read model → safe retry/recovery.
5. Convert only evidence-confirmed defects into small implementation PRs with regression tests. Do not broadly rewrite authorization or data models to satisfy a conceptual checklist.
6. A row can become VERIFIED PASS only when its exact commit, command/scenario, raw result and environment are recorded. Live claims additionally require deployed-commit and production-safe evidence.
7. Keep ads **NO-GO** for confirmed P0/P1 defects and any mandatory production gate that remains unverified. Keep lower-risk enhancements separate from launch blockers.

### Required defect register fields

For every confirmed defect, record: perspective ID; severity; affected actor/role and tenant/entity; source of truth; reproduction; negative control; customer/business consequence; smallest safe fix; regression test; migration/deployment requirement; verification artifact; and release-gate impact.
