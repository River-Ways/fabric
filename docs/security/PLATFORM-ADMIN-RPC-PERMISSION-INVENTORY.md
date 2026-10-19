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
| `emit_platform_activity(text,text,uuid,text,text,text,text,jsonb)` | Yes | Authenticated EXECUTE; actor identity derived server-side; nonempty event type; severity normalized; top-level payload keys filtered | Client-callable global telemetry writer; caller supplies business ID, event type, feature, result, severity, service, correlation ID and payload | Constrained client telemetry; separate trusted system emitter |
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
| `run_integrity_repairs_internal()` | Yes | Internal maintenance path; writer-reachability guard revokes client execution and cron schedules it | Cross-tenant repair engine | No client capability; scheduler/service-only |

The two `20260909233000` and `20260909235900` security-surface migrations both dynamically revoke authenticated and anonymous EXECUTE for `platform_ops()`, `riverways_platform_analytics()`, `riverways_payment_investigation(...)`, and selected other SECURITY DEFINER routines. The inspected source search found the original grants and these later revokes, but did not establish a later re-grant for these exact signatures. This is a **migration/grant reconciliation item**, not proof of the current production ACL. Before implementing new permissions, inspect the ordered migration chain and deployed `pg_proc.proacl`/effective privileges through an authorized database session.

This table is intentionally limited to functions whose bodies or relevant grant/revoke statements were inspected. It is not the full set of RPCs, edge endpoints, triggers, or governance mutations used by the console.

## 3. Important source findings

### Broad gate on unrelated data classes

Most River Ways readers use the same `is_riverways_admin()` boolean. A health-only operator cannot be distinguished from a payment investigator or identity-search operator at those functions' authorization boundary.

### Grant/revoke drift may affect application reachability

The later security follow-up migrations revoke authenticated execution on three RPCs that earlier migrations grant and the contract manifest marks security-sensitive: `platform_ops()`, `riverways_platform_analytics()`, and `riverways_payment_investigation(...)`. These changes may be deliberate service-only closures or may break browser RPC calls. The source alone does not prove which behavior is intended or what is deployed. Trace current call sites and verify deployed grants before changing either side; do not blindly re-grant these functions.

### Account labels do not implement roles

`riverways_assign_account_type` changes a label, not a capability. Its emitted event `security.permission_changed` incorrectly implies a security privilege change and should be renamed to an account-classification event.

### Activity emitter is a trust boundary

`emit_platform_activity` is intentionally callable by authenticated users. It derives the actor identity, but accepts event type, business ID, feature, result, service, correlation ID, and payload from the caller. In the inspected body it checks event type only for null/empty, normalizes invalid severity, and obtains a business name for any supplied business ID. No membership check for that business ID or event-type allowlist is visible. This can allow misleading telemetry or cross-tenant attribution unless another control constrains the inputs.

The sanitizer only filters top-level JSON keys. Nested credential-shaped keys survive because nested objects are passed through unchanged. A key filter also cannot guarantee that free-text values contain no sensitive data.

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
- `platform.integrity.read` / `platform.integrity.repair` (repair should remain service/scheduler-only unless a reviewed approval workflow is built)
- `platform.analytics.read`
- `platform.audit.read` (append-only audit evidence; no edit/delete)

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
10. Role grant/revoke requires reason, records actor/target/old-new/outcome, prevents self-escalation, and prevents removal of the last active platform owner.
11. Authorization errors fail closed and do not reveal whether a target identity, tenant, or payment exists.
12. Security report intake is private to authorized platform personnel and is not exposed by public search or customer roles.

## 6. Safe implementation sequence

1. Finish the full inventory from the 12 console tabs, all SQL definitions/grants, edge functions, and actual write paths.
2. Reconcile later migration revokes against call sites and the intended service/browser boundary before any grant changes.
3. Design a capability schema and helper with a server-side fail-closed check; do not infer permissions from email domain, customer role, or account label.
4. Build controlled grant/revoke and append-only audit functions with last-owner protection and a tested recovery route.
5. Migrate read-only functions in small batches with direct-RPC negative tests; separate aggregate data from identity and tenant metadata.
6. Harden the activity emitter and sanitizer independently with regression tests.
7. Keep repair execution scheduler/service-only until a separate safe approval design is verified.
8. Keep production migration/deployment blocked until backup/recovery and release prerequisites are satisfied.

## Non-claims

This is source review, not proof of deployed production state, full RPC coverage, or a passing security certification. No runtime code, database, production state, or CI workflow was changed by this inventory work. The ads gate remains a separate release decision.
