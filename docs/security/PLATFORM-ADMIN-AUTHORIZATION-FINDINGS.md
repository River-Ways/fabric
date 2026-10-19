# Platform Admin Authorization Findings

Status: partial source review only; production deployment and complete RPC coverage are unverified.

## Finding 1 — Broad platform gate

Selected source migrations use `public.is_riverways_admin()` for overview, activity/search, user and organization activity, AI activity, billing, security/error centers, self-healing, analytics, account management, and payment investigation. This provides a coarse platform boundary but does not demonstrate separate security, support, finance, operations, and audit permissions.

Action: introduce server-side capability checks and migrate privileged RPCs in batches. Keep the allowlist as a temporary coarse gate while migrating. Do not infer permissions from customer roles or account labels.

## Finding 2 — Account labels are not permissions

`riverways_account_types.account_type` accepts labels such as owner, admin, finance, operations, and viewer. Its migration explicitly says these labels are not tenant permissions. The assignment RPC checks the broad platform gate, updates a label, and emits `security.permission_changed`.

Action: label this UI as account classification, not security-role management. True platform grant/revoke operations need dedicated RPCs and attributable audit events.

## Finding 3 — Payment investigation has cross-tenant financial visibility

`riverways_payment_investigation()` can return transaction, business, amount/currency, attribution, subscription, and entitlement details. It uses the same broad platform gate.

Action: require a dedicated payment-investigation capability; minimize returned fields; separately gate any write/refund/reconciliation operation; test that an operator without finance permission receives no financial payload.

## Finding 4 — Identity and activity search need scoped access

Global search and activity readers expose user emails, organization names, events, and metadata under the broad gate. Payload sanitization does not replace least-privilege access controls.

Action: separate aggregate health from identity and tenant-specific drill-down; minimize fields and test exclusions.

## Finding 5 — Self-healing must separate reading from repair

The console exposes self-healing. Internal repair execution must remain unavailable to ordinary client roles. Read access to findings must not imply authority to change tenant data.

Action: separate `platform.integrity.read` from `platform.integrity.repair`; require dry-run, approval for critical actions, idempotency, before/after evidence, and rollback planning.

## Proposed capabilities (not existing grants)

- `platform.health.read`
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

## Next safe sequence

1. Enumerate every privileged RPC/edge endpoint from migrations, call sites, and RPC manifests.
2. Record function signature, security-definer status, grants, data sensitivity, read/write impact, and required capability.
3. Add explicit grants and server-side checks; never infer from email domain, customer role, or account label.
4. Add controlled grant/revoke flows, last-owner protection, reason and audit history.
5. Add negative tests before migrating reader/writer functions.
6. Keep production migration/deployment blocked until backup/restore and release prerequisites are satisfied.

This is a partial source review, not proof of live deployment or complete authorization coverage. No runtime code, database, or production state was changed.
