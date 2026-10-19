# Platform Admin RPC Permission Inventory

**Status:** Source-level inventory; not a production verification or authorization certification.  
**Base:** Repository source reviewed on branch `docs/platform-admin-rpc-permission-inventory` against migration sources on `main`.  
**Purpose:** Map the existing River Ways control plane before changing authorization.

## 1. Existing platform boundary

- `/riverways-admin` uses a frontend gate via `isRiverwaysAdmin()`; this is not sufficient authorization for each SQL operation.
- `public.is_riverways_admin()` compares the authenticated user's email with the RLS-protected `public.riverways_admins` allowlist.
- The console presents 12 areas under the same broad platform check: Live Activity, Accounts, Users, Organizations, AI Activity, Billing, Payments, Security, Errors, Self-Healing, Analytics, and System Governance.
- `riverways_account_types.account_type` values such as `owner`, `admin`, `finance`, and `viewer` are labels, not permission grants.
- The proposed capability names below do not currently exist as verified grants.

## 2. Confirmed RPC-level inventory

| Function / signature | SECURITY DEFINER | Current server-side gate or behavior | Data / impact | Proposed capability |
|---|---|---|---|---|
| `is_riverways_admin()` | Yes | Auth email in `riverways_admins` | Broad platform admission boolean | Keep as temporary coarse gate |
| `riverways_admin_overview()` | Yes | Calls `is_riverways_admin()` | Platform counts, recent error details, integration and incident counts | `platform.health.read` |
| `riverways_admin_list_accounts(text)` | Yes | Calls `is_riverways_admin()` | Auth user IDs/emails and creation dates | `platform.accounts.read` |
| `riverways_assign_account_type(uuid,text)` | Yes | Calls `is_riverways_admin()`; writes operational label | Account-label mutation; emits `security.permission_changed` misleadingly | `platform.accounts.label`; rename event |
| `emit_platform_activity(text,text,uuid,text,text,text,text,jsonb)` | Yes | Authenticated execution; actor ID/email derived server-side; nonempty event type; severity normalized; top-level payload keys filtered | Client-callable global telemetry writer; caller supplies business ID, event type, feature, result, severity, service, correlation ID and payload; no tenant membership check visible in this function | Separate trusted system emitter from constrained client telemetry |
| `riverways_activity_feed(integer,text,text,uuid,text)` | Yes | Calls `is_riverways_admin()` | Event payload, actor email, tenant name, filters by tenant/user | `platform.activity.read`; identity/tenant filters separately |
| `riverways_global_search(text)` | Yes | Calls `is_riverways_admin()` | Searches auth users, businesses, event payload text, incidents, public RPC names | `platform.activity.read`, plus `platform.identity.read` and `platform.tenant_metadata.read` for corresponding result groups |
| `riverways_user_activity(text)` | Yes | Calls `is_riverways_admin()` | Identity-linked event counts and recent activity | `platform.identity.read` |
| `riverways_org_activity(uuid)` | Yes | Calls `is_riverways_admin()` | Business name, staff count, tenant activity | `platform.tenant_metadata.read` |
| `riverways_ai_activity(integer)` | Yes | Calls `is_riverways_admin()` | AI usage aggregates plus actor emails and recent event metadata | `platform.ai_activity.read`; identity details separately gated |
| `riverways_billing_activity()` | Yes | Calls `is_riverways_admin()` | Plan/status aggregates and recent business subscription rows | `platform.billing.read` |
| `riverways_security_center()` | Yes | Calls `is_riverways_admin()` | Security event aggregates and recent actor-linked critical stream | `platform.security.read` |
| `riverways_error_center()` | Yes | Calls `is_riverways_admin()` | Error messages, source details, business IDs, incidents | `platform.errors.read`; tenant details separately gated |
| `riverways_self_healing()` | Yes | Calls `is_riverways_admin()` | Repair status and error messages; reader only | `platform.integrity.read` |
| `riverways_platform_analytics()` | Yes | Calls `is_riverways_admin()` | Cross-platform adoption/usage aggregates | `platform.analytics.read` |
| `riverways_payment_investigation(text,text,integer)` | Yes | Calls `is_riverways_admin()`; authenticated EXECUTE grant | Cross-tenant payment/plan/customer identity, transaction and attribution details | `platform.payments.investigate`; no implied write/refund rights |
| `run_integrity_repairs_internal()` | Yes | Internal maintenance path; separate source guard revokes client reachability and cron schedules execution | Cross-tenant repair engine | No client capability; scheduler/service-only execution |

The activity-reader signatures above are from the inspected activity migration. This is not yet a complete list of every console RPC, edge endpoint, mutation, trigger, or alternate definition in the repository. Where an exact function's grants or full body were not individually inspected, that is intentionally not inferred from the table.

## 3. Important source findings

### Broad gate on unrelated data classes

Most platform readers use the same `is_riverways_admin()` boolean. A health-only operator cannot currently be distinguished from a payment investigator or identity-search operator at those functions' server-side authorization boundary.

### Account labels do not implement roles

`riverways_assign_account_type` changes a label, not a capability. Its emitted event `security.permission_changed` incorrectly implies a security privilege change and should be renamed to a classification/account-label event.

### Activity emitter is a trust boundary

`emit_platform_activity` is intentionally callable by authenticated users. It derives the actor identity, but accepts event type, business ID, feature, result, service, correlation ID, and payload from the caller. In the inspected body it checks event type only for null/empty, normalizes invalid severity, and obtains a business name for any supplied business ID. No membership check for that business ID or event-type allowlist is visible. This can allow misleading telemetry or cross-tenant attribution unless a separate control constrains the inputs.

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
2. Design a capability schema and helper with a server-side fail-closed check; do not infer permissions from email domain, customer role, or account label.
3. Build controlled grant/revoke and append-only audit functions with last-owner protection and a tested recovery route.
4. Migrate read-only functions in small batches with direct-RPC negative tests; separate aggregate data from identity and tenant metadata.
5. Harden the activity emitter and sanitizer independently with regression tests.
6. Keep repair execution scheduler/service-only until a separate safe approval design is verified.
7. Keep production migration/deployment blocked until backup/recovery and release prerequisites are satisfied.

## Non-claims

This is source review, not proof of deployed production state, full RPC coverage, or a passing security certification. No runtime code, database, production state, or CI workflow was changed by this inventory work. The ads gate remains a separate release decision.
