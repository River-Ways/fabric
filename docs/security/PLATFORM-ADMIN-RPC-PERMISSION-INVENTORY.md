# Platform Admin RPC Permission Inventory

**Status:** Source-level inventory; not a production verification or authorization certification.  
**Base:** Repository source reviewed on branch `docs/platform-admin-rpc-permission-inventory`, comparing definitions and later grant/revoke migrations on `main`.  
**Purpose:** Map the existing River Ways control plane before changing authorization.

## 1. Existing platform boundary

- `/riverways-admin` uses a frontend gate via `isRiverwaysAdmin()`; this is not sufficient authorization for each SQL operation.
- `public.is_riverways_admin()` compares the authenticated user's email with the RLS-protected `public.riverways_admins` allowlist.
- The console presents 12 areas under the same broad platform check: Live Activity, Accounts, Users, Organizations, AI Activity, Billing, Payments, Security, Errors, Self-Healing, Analytics, and System Governance.
- `riverways_account_types.account_type` values such as `owner`, `admin`, `finance`, and `viewer` are labels, not permission grants.
- Proposed capability names below do not currently exist as verified grants.

## 2. Confirmed RPC-level inventory

| Function / signature | SECURITY DEFINER | Source-observed gate/grants | Data / impact | Proposed capability |
|---|---|---|---|---|
| `is_riverways_admin()` | Yes | Auth email in `riverways_admins`; authenticated EXECUTE | Broad platform admission boolean | Temporary coarse gate |
| `riverways_admin_overview()` | Yes | Calls `is_riverways_admin()` | Platform counts, recent error details, integration and incident counts | `platform.health.read` |
| `riverways_admin_list_accounts(text)` | Yes | Calls `is_riverways_admin()`; authenticated EXECUTE in account migration | Auth user IDs/emails and creation dates | `platform.accounts.read` |
| `riverways_assign_account_type(uuid,text)` | Yes | Calls `is_riverways_admin()`; authenticated EXECUTE in account migration | Account-label mutation; emits `security.permission_changed` misleadingly | `platform.accounts.label`; rename event |
| `emit_platform_activity(text,text,uuid,text,text,text,text,jsonb)` | Yes | Authenticated EXECUTE; actor identity derived server-side; event type only checked for null/empty; severity normalized; top-level payload keys filtered | Client-callable global telemetry writer; caller supplies business ID, event type, feature, result, severity, service, correlation ID and payload | Constrained client telemetry; separate trusted system emitter |
| `riverways_activity_feed(integer,text,text,uuid,text)` | Yes | Calls `is_riverways_admin()`; activity migration grants reader family to authenticated | Event payload, actor email, tenant name, filters by tenant/user | `platform.activity.read`; identity/tenant details separately |
| `riverways_global_search(text)` | Yes | Calls `is_riverways_admin()`; reader-family grant in activity migration | Searches auth users, businesses, event payload text, incidents, public RPC names | `platform.activity.read`, plus `platform.identity.read` and `platform.tenant_metadata.read` |
| `riverways_user_activity(text)` | Yes | Calls `is_riverways_admin()`; reader-family grant in activity migration | Identity-linked event counts and recent activity | `platform.identity.read` |
| `riverways_org_activity(uuid)` | Yes | Calls `is_riverways_admin()`; reader-family grant in activity migration | Business name, staff count, tenant activity | `platform.tenant_metadata.read` |
| `riverways_ai_activity(integer)` | Yes | Calls `is_riverways_admin()`; reader-family grant in activity migration | AI usage aggregates plus actor emails and recent event metadata | `platform.ai_activity.read`; identity details separately gated |
| `riverways_billing_activity()` | Yes | Calls `is_riverways_admin()`; reader-family grant in activity migration | Plan/status aggregates and recent business subscription rows | `platform.billing.read` |
| `riverways_security_center()` | Yes | Calls `is_riverways_admin()`; reader-family grant in activity migration | Security aggregates and recent actor-linked critical stream | `platform.security.read` |
| `riverways_error_center()` | Yes | Calls `is_riverways_admin()`; reader-family grant in activity migration | Error messages, source details, business IDs, incidents | `platform.errors.read`; tenant details separately |
| `riverways_self_healing()` | Yes | Calls `is_riverways_admin()`; reader-family grant in activity migration | Repair status and error messages; reader only | `platform.integrity.read` |
| `riverways_platform_analytics()` | Yes | Calls `is_riverways_admin()`; initial authenticated grant later revoked by security follow-up migration | Cross-platform adoption/usage aggregates | `platform.analytics.read`; verify intended client reachability |
| `riverways_payment_investigation(text,text,integer)` | Yes | Initial migration grants authenticated; later security follow-up migrations revoke EXECUTE from both `anon` and `authenticated` | Cross-tenant payment/plan/customer identity, transaction and attribution details | `platform.payments.investigate`; verify intended access path |
| `platform_ops()` | Yes | Uses `is_platform_admin()`; initial dashboard migration grants authenticated; later security follow-up migrations revoke EXECUTE from both `anon` and `authenticated` | Aggregate/structural health, errors and incidents | Separate platform-ops capability; verify intended access path |
| `_governance_guard()` | Yes | Delegates to `is_riverways_admin()`; authenticated EXECUTE | Same broad gate for System Governance RPCs | Replace with capability-specific checks in controlled batches |
| `governance_overview()`, `governance_self_health()`, `incidents_feed(integer)`, `autonomy_feed(integer)`, `decisions_feed(text,integer)`, `search_audit(text,text,integer)` | Yes | Each uses `_governance_guard()`; authenticated EXECUTE in governance migration | Governance, autonomy, decision, audit and compliance information | Separate read capabilities by data class |
| `create_incident(text,text,text,text,text,uuid)`, `transition_incident(uuid,text,text)` | Yes | Each uses `_governance_guard()`; authenticated EXECUTE | Creates and changes incident lifecycle state | `platform.incidents.manage` |
| `create_human_decision(...)`, `decide_human_decision(uuid,text,text,boolean)` | Yes | Each uses `_governance_guard()`; authenticated EXECUTE; later step-up migration adds `p_step_up` to decision path | Creates decision requests and records approval/rejection | `platform.decisions.manage` plus server-enforced step-up |
| `queue_autonomy_action(...)`, `record_autonomy_attempt(uuid,boolean,text)` | Yes | Each uses `_governance_guard()`; authenticated EXECUTE | Queues or advances autonomous actions | Separate `platform.autonomy.queue` / service-only execution capabilities |
| `record_audit(...)`, `publish_compliance_report(...)` | Yes | Each uses `_governance_guard()`; authenticated EXECUTE | Writes audit entries and compliance reports | Restrict audit writes to trusted mutation wrappers; `platform.compliance.publish` separately |
| `run_integrity_repairs_internal()` | Yes | Internal maintenance path; writer-reachability guard revokes client execution and cron schedules it | Cross-tenant repair engine | No client capability; scheduler/service-only |

The two `20260909233000` and `20260909235900` security-surface migrations both dynamically revoke authenticated and anonymous EXECUTE for `platform_ops()`, `riverways_platform_analytics()`, `riverways_payment_investigation(...)`, and selected other SECURITY DEFINER routines. The inspected source search found original grants and these later revokes, but did not establish a later re-grant for these exact signatures. This is a **migration/grant reconciliation item**, not proof of current production ACL. Before changing grants, inspect the ordered migration chain and deployed effective privileges through an authorized database session.

The governance frontend also invokes the `decide_human_decision` overload with `p_step_up`; a later migration adds that overload. The base governance migration alone is therefore not enough to determine the final signature. This illustrates why inventory must reconcile all later definitions and grants, not just the first migration.

This is not a complete list of every RPC, edge endpoint, trigger, or governance mutation used by the console. It covers the inspected function families and flags remaining coverage work.

## 3. Important source findings

### Broad gate on unrelated data classes

Most River Ways readers and System Governance RPCs use the same `is_riverways_admin()` boolean. A health-only operator cannot be distinguished from a payment investigator, audit reader, or governance mutator at those functions' authorization boundary.

### Grant/revoke drift may affect application reachability

The later security follow-up migrations revoke authenticated execution on three RPCs that earlier migrations grant and the contract manifest marks security-sensitive: `platform_ops()`, `riverways_platform_analytics()`, and `riverways_payment_investigation(...)`. These changes may be deliberate service-only closures or may break browser RPC calls. Source alone does not prove intended or deployed behavior. Trace call sites and verify deployed grants before changing either side; do not blindly re-grant these functions.

### Account labels do not implement roles

`riverways_assign_account_type` changes a label, not a capability. Its emitted event `security.permission_changed` incorrectly implies a security privilege change and should be renamed to an account-classification event.

### Activity emitter is a trust boundary

`emit_platform_activity` is intentionally callable by authenticated users. It derives the actor identity, but accepts event type, business ID, feature, result, service, correlation ID, and payload from the caller. In the inspected body it checks event type only for null/empty, normalizes invalid severity, and obtains a business name for any supplied business ID. No membership check for that business ID or event-type allowlist is visible. This can allow misleading telemetry or cross-tenant attribution unless another control constrains the inputs.

The sanitizer only filters top-level JSON keys. Nested credential-shaped keys survive because nested objects are passed through unchanged. A key filter also cannot guarantee that free-text values contain no sensitive data.

### Governance mutation authority is also broad

System Governance includes incident transitions, incident creation, human-decision creation/approval/rejection, autonomy queue/attempt updates, audit writes, and compliance report publishing. These RPCs use `_governance_guard()`, which simply delegates to the broad River Ways allowlist. UI confirmation is not a substitute for a server-enforced capability and step-up policy. Audit writes should be emitted by trusted mutation wrappers rather than being freely writable by every platform operator.

### Self-healing read and execution are different paths

`riverways_self_healing()` is a read-only status reader in the inspected migration. The separate `run_integrity_repairs_internal()` is an internal maintenance path; the repository's writer-reachability guard says there is no client caller and closes client execution, while cron schedules it. Do not expose this function as a platform-admin UI action. Review scheduler ownership, function grants, and repair audit evidence separately.

### Payment investigation is not a general admin permission

The payment RPC returns a cross-tenant support view with financial and identity-linked details. A platform account's general admission should not imply access to these fields. Refund, reconciliation, and subscription mutation permissions must remain separate.

## 4. Proposed capability vocabulary (not existing grants)

- `platform.console.read`
- `platform.health.read`
- `platform.accounts.read` / `platform.accounts.label`
- `platform.roles.grant` / `platform.roles.revoke`
- `platform.activity.read`
- `platform.identity.read`
- `platform.tenant_metadata.read`
- `platform.ai_activity.read`
- `platform.billing.read`
- `platform.payments.investigate`
- `platform.security.read` / `platform.security.reports.manage`
- `platform.errors.read`
- `platform.incidents.manage`
- `platform.decisions.manage`
- `platform.autonomy.queue`
- `platform.integrity.read` / `platform.integrity.repair` (repair remains scheduler/service-only unless a reviewed approval workflow is built)
- `platform.analytics.read`
- `platform.audit.read` (append-only; no edit/delete)
- `platform.compliance.publish`

## 5. Required negative tests

Tests must invoke SQL RPCs directly under representative auth identities; frontend-only visibility tests are insufficient.

1. Anonymous and ordinary authenticated users receive no platform payload and cannot mutate platform state.
2. Customer organization owner/admin receives no platform authority by virtue of customer role.
3. Health-only operator cannot search identities, inspect payments, view security details, or execute repair.
4. Revoked platform grant stops working on the next request.
5. Setting account label to `owner` or `admin` creates no capability grant.
6. Payment investigation without its dedicated capability returns no customer/payment data.
7. Internal integrity repair is not executable by `anon` or `authenticated`; scheduled execution remains intact.
8. Activity emitter rejects or safely normalizes unapproved event types and cross-tenant business IDs.
9. Recursive sanitizer test covers nested `token`, `secret`, `password`, `session`, API keys, arrays, and sensitive free-text payloads.
10. Governance operator with read-only capability cannot create/transition incidents, decide human decisions, queue autonomy actions, write audit rows, or publish reports.
11. Step-up for human decisions is enforced server-side and cannot be bypassed by calling the RPC directly with a false or omitted flag.
12. Role grant/revoke requires reason, records actor/target/old-new/outcome, prevents self-escalation, and prevents removal of the last active platform owner.
13. Authorization errors fail closed and do not reveal whether a target identity, tenant, or payment exists.
14. Security report intake is private to authorized platform personnel and is not exposed by public search or customer roles.

## 6. Safe implementation sequence

1. Finish the full inventory from all console tabs, SQL definitions/grants, edge functions, and actual write paths.
2. Reconcile later migration revokes against call sites and the intended service/browser boundary before any grant changes.
3. Design a capability schema and helper with a server-side fail-closed check; do not infer permissions from email domain, customer role, or account label.
4. Build controlled grant/revoke and append-only audit functions with last-owner protection and a tested recovery route.
5. Migrate read-only functions in small batches with direct-RPC negative tests; separate aggregate data from identity and tenant metadata.
6. Harden the activity emitter and sanitizer independently with regression tests.
7. Move governance writes behind named capabilities and trusted audit wrappers; retain server-enforced step-up for sensitive decisions.
8. Keep repair execution scheduler/service-only until a separate safe approval design is verified.
9. Keep production migration/deployment blocked until backup/recovery and release prerequisites are satisfied.

## Non-claims

This is source review, not proof of deployed production state, full RPC coverage, or a passing security certification. No runtime code, database, production state, or CI workflow was changed by this inventory work. The ads gate remains a separate release decision.

## 8. Additional boundary found: two platform-admin systems

The repository has **two distinct allowlists** and routes beyond the River Ways console:

- `public.is_riverways_admin()` gates `/riverways-admin` and the River Ways control plane.
- `public.is_platform_admin()` gates `/platform-ops` and the builder/platform-operations surfaces through `platform_admins`.

They are both platform-level authorities, not customer roles, but they are not interchangeable. The initial platform-ops migration explicitly describes `platform_ops()` as `is_platform_admin()`-gated. The later security-surface follow-up migrations revoke authenticated and anonymous EXECUTE for `platform_ops()`; the UI wrapper still calls `supabase.rpc('platform_ops')`. This is a concrete call-site/grant mismatch to reconcile, not a reason to re-grant blindly.

The production contract reconciliation migration also defines `platform_admins`, `is_platform_admin()`, and `builder_dashboard()`. The inventory must cover this authority separately before designing a unified role table. A safe future model may centralize platform role assignments, but compatibility must preserve distinct capabilities and avoid silently expanding either allowlist's authority.

## 9. Integrity repair negative test already exists

The repository contains `tests/database/13_internal_writer_reachability.sql`. Its explicit assertions fail if `anon` or `authenticated` can execute `run_integrity_repairs_internal()`. Preserve this test as a non-negotiable regression check; do not weaken it to make admin UI calls pass. The scheduler path and client-facing read-only health surface must remain separate.

## 10. Source-inventory follow-up: frontend callers and migration history

Additional inspected callers:

- `src/lib/businessOS.ts` calls `platform_ops()` from the platform-operations dashboard.
- `src/lib/paymentInvestigation.ts` calls `riverways_payment_investigation(text,text,integer)` from the River Ways payment investigation panel.
- `src/lib/governanceControl.ts` locally checks `isRiverwaysAdmin()` before calling governance RPCs. This frontend check is defense-in-depth only; the SQL RPC must authorize every request independently.
- `src/pages/RiverwaysAdmin.tsx` presents all 12 operational/governance tabs under the same outer console admission check; tab visibility is not a permission boundary.

The initial payment migration grants authenticated EXECUTE to `riverways_payment_investigation(text,text,integer)`; later security-surface migrations revoke it. The browser caller remains in source. That means the repository currently has an unresolved intended-access question: either provide a deliberately authorized server-side path or keep the browser call closed and make the UI fail clearly. Do not restore direct authenticated execution before verifying the final ordered ACL, function body, and an explicit privacy-safe access design.

## 11. Next implementation gate

Do not start a broad schema migration yet. The smallest useful implementation step is to add a **read-only inventory/certification check** that:

1. Enumerates every platform RPC in `supabase/constitution/rpc-manifest.json` and `governance/production_plan.json` that is security-sensitive or uses either platform allowlist.
2. Cross-references all migration definitions, grants, revokes, and frontend call sites.
3. Fails on unresolved authenticated callers whose final source-level ACL is revoked, unless explicitly annotated as intentionally disabled/service-only.
4. Retains direct SQL negative tests for anonymous/non-platform callers and service-only maintenance functions.
5. Labels all findings as source-derived until run against the deployed database using an authorized connection.

This can be built and tested without production DB access, paid services, changing grants, or running production writes. A later capability migration remains blocked on a complete signature-level inventory, reviewed recovery/owner-preservation design, and the project's backup/release prerequisites.

## 12. Reuse existing security tooling rather than create a parallel auditor

Further source review found `scripts/check_rpc_authorization.py`, which already statically audits SECURITY DEFINER writers for unguarded writes, anonymous reachability, and caller-forged actor fields. It has an explicit exception allowlist and explains that dynamic migration ACL sweeps cannot be fully resolved statically. This should be extended or composed with a platform-specific check rather than replaced by a second generic SQL parser.

The repository also has:
- `supabase/constitution/rpc-manifest.json` — 622-function manifest with source file, frontend-reference and security-sensitive metadata.
- `governance/production_plan.json` — classified production object inventory, including function call-site metadata.
- `governance/ordered_migrations.json` — ordered source migration inventory.
- `tests/database/13_internal_writer_reachability.sql` — database-level negative privilege assertions for service-only maintenance functions.

A source-only consistency check can consume these existing artifacts and flag platform-specific mismatches. It must not imply that static scans establish final PostgreSQL ACLs: dynamic `pg_proc` sweeps, overload signatures, and deployed migration history still require an authorized database verification. The current environment has not established that database access, so the live-ACL part remains **BLOCKED / unverified**.
