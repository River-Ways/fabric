# Platform Admin Authorization Findings

Status: partial source review only; production deployment and complete RPC coverage are unverified.

## Finding 1 — Broad platform gate

Selected source migrations use `public.is_riverways_admin()` for overview, activity/search, user and organization activity, AI activity, billing, security/error centers, self-healing, analytics, account management, and payment investigation. The route also renders all 12 console tabs after one boolean check. This is a coarse platform boundary, not least-privilege authorization by job function.

Action: introduce server-side capability checks and migrate privileged RPCs in batches. Keep the allowlist as a temporary coarse gate while migrating. Do not infer permissions from customer roles or account labels.

## Finding 2 — Account labels are not permissions

`riverways_account_types.account_type` accepts labels such as owner, admin, finance, operations, and viewer. Its migration explicitly says these labels are not tenant permissions. The assignment RPC checks the broad platform gate, updates a label, and emits `security.permission_changed`.

Action: label this UI as account classification, not security-role management. True platform grant/revoke operations need dedicated RPCs and attributable audit events. Rename the event for label-only changes so it does not falsely claim a permission change.

## Finding 3 — Payment investigation has cross-tenant financial visibility

`riverways_payment_investigation(text,text,integer)` is SECURITY DEFINER and granted to authenticated callers, with authorization enforced inside the function by `is_riverways_admin()`. It can look up by provider reference or customer email, and returns business identity, plan, amount/currency, transaction status and timestamps, attribution metadata, and payment-chain stage details.

Action: require a dedicated payment-investigation capability; minimize returned fields; separately gate any write/refund/reconciliation operation; test that an operator without finance permission receives no financial payload. The function's current output is a cross-tenant financial support view, not a general admin overview.

## Finding 4 — Identity and activity search need scoped access

The inspected activity migration confirms SECURITY DEFINER reader functions for the activity feed, global search, user activity, organization activity, AI activity, billing activity, security center, error center, self-healing and analytics. The feed includes actor email and business name; global search queries `auth.users`, organizations, event payload text, incidents and RPC names; user/org drill-down returns identity-linked activity. These are more sensitive than aggregate service health.

The payload sanitizer inspected in the same migration drops credential-shaped keys at the top level of a JSON object. It does not recursively sanitize nested objects, and a key-name filter is not a guarantee that arbitrary values contain no personal or secret data.

Action: separate aggregate health from identity and tenant-specific drill-down; minimize fields; make sanitizer recursive or constrain payload schemas; add negative tests for nested credential-shaped keys and sensitive values.

## Finding 5 — Client-callable activity emitter needs input-boundary tests

`emit_platform_activity(...)` is SECURITY DEFINER and executable by authenticated users. It derives the actor ID/email server-side and sanitizes payload keys, but accepts caller-provided event type, business ID, result, severity, service, correlation ID and payload. The inspected function checks event type non-empty and normalizes invalid severity, but this is not an event-type allowlist and does not establish that the caller belongs to the supplied business. A signed-in user could potentially create misleading operational events or attribute them to another tenant unless other controls outside this function constrain the inputs.

Action: validate event types/features/results against an allowlist; derive or verify tenant membership server-side; constrain caller-settable severity/service; add direct-RPC tests for cross-tenant IDs, forged security event names, and spoofed operational metadata. Keep trusted system emitters distinct from client telemetry.

## Finding 6 — Self-healing must separate reading from repair

The console exposes self-healing metrics and recent repair records under the broad gate. A reader's visibility must not imply authority to execute repairs. Source review of this reader alone does not establish the authorization of every underlying repair pathway.

Action: separate `platform.integrity.read` from `platform.integrity.repair`; require dry-run, approval for critical actions, idempotency, before/after evidence, and rollback planning. Inventory and test the actual repair execution path before changing it.

## Finding 7 — SECURITY DEFINER and grants require per-function review

The inspected migrations declare multiple readers SECURITY DEFINER and grant execution to authenticated callers after revoking public/anon execution. Therefore, UI hiding is not an authorization control: each RPC must enforce the correct capability before returning data or performing a mutation. A global boolean check at the React route is not enough to authorize individual server operations.

Action: for every function record the exact signature, SECURITY DEFINER status, search_path, EXECUTE grants, server-side guard, returned data class, and whether it mutates state. Test direct RPC invocation rather than only the UI.

## Proposed capabilities (not existing grants)

- `platform.console.read` and `platform.health.read`
- `platform.accounts.read` and `platform.accounts.label`
- `platform.roles.grant` and `platform.roles.revoke`
- `platform.activity.read`
- `platform.identity.read` and `platform.tenant_metadata.read`
- `platform.ai_activity.read`
- `platform.billing.read` and `platform.payments.investigate`
- `platform.security.read` and `platform.security.reports.manage`
- `platform.errors.read`
- `platform.integrity.read` and `platform.integrity.repair`
- `platform.analytics.read`
- `platform.audit.read` (read-only; no edit/delete permission)

## Required negative tests

Each test must invoke the SQL RPC directly as the test identity, not merely test the frontend route.

1. Anonymous caller: no privileged payload and no mutation.
2. Authenticated ordinary customer: no platform payload or mutation, even if the customer is an org owner/admin.
3. Platform operator with health-only grant: health aggregate works; identity, payment, security, and repair data are denied.
4. Revoked operator: previously granted access stops immediately on the next call.
5. Account classification change to `owner` or `admin`: grants no platform capability.
6. Payment investigation without `platform.payments.investigate`: no customer/payment payload.
7. Integrity reader without repair capability: can inspect approved findings but cannot run repair.
8. Activity emitter: cross-tenant business IDs and forged privileged event names are rejected or safely normalized.
9. Role grant/revoke: no self-escalation, no removal of the last active platform owner, mandatory reason, actor/target/old-new values/outcome recorded.
10. Sanitizer: nested `token`, `secret`, `password`, `session` and credential-shaped values are not persisted or returned.
11. Error path: authorization failure and missing permission fail closed without leaking whether a target user/tenant/payment exists.

## Next safe sequence

1. Enumerate every privileged RPC/edge endpoint from migrations, call sites, and RPC manifests.
2. Record function signature, SECURITY DEFINER status, grants, data sensitivity, read/write impact, and required capability.
3. Add explicit grants and server-side checks; never infer from email domain, customer role, or account label.
4. Add controlled grant/revoke flows, last-owner protection, reason and audit history.
5. Add negative tests before migrating reader/writer functions.
6. Keep production migration/deployment blocked until backup/recovery and release prerequisites are satisfied.

This remains a partial source review, not proof of live deployment or complete authorization coverage. No runtime code, database, or production state was changed.
