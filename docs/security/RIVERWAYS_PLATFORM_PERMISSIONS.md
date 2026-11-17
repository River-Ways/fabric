# River Ways platform permission boundary

## Why this exists

The legacy `is_riverways_admin()` function is a broad console-entry check. It is not a responsibility-specific authorization decision. Customer-business roles and `riverways_account_types` are not platform permissions and must never be used as substitutes.

## Roles and permission map

| Platform role | Explicit permission keys |
|---|---|
| `platform_owner` | All 18 keys listed below |
| `platform_admin` | `platform.accounts.read`, `platform.errors.read`, `platform.ai_activity.read`, `platform.operations.read`, `platform.accounts.manage`, `support.cases.read`, `platform.activity.read`, `platform.org_activity.read`, `platform.integrity.read` |
| `security_admin` | `security.reports.read`, `security.reports.manage`, `security.audit.read` |
| `support_operator` | `support.cases.read` |
| `finance_admin` | `finance.operations`, `finance.payment.confirm` |
| `auditor` | `platform.operations.read`, `security.audit.read`, `platform.audit.read` |

The final SQL permission map contains these 18 keys: `platform.governance`, `platform.accounts.read`, `platform.errors.read`, `platform.ai_activity.read`, `platform.operations.read`, `platform.accounts.manage`, `security.reports.read`, `security.reports.manage`, `security.audit.read`, `support.cases.read`, `finance.operations`, `platform.audit.read`, `platform.activity.read`, `platform.org_activity.read`, `platform.integrity.read`, `platform.user_activity.read`, `platform.global_search.read`, and `finance.payment.confirm`. The SQL permission function is the source of truth. Unknown permission keys return false.

## Provisioning and recovery

- Grants are attached to `auth.users.id`, not email strings, tenant roles, or account labels.
- A target must already be in the explicit River Ways operator allowlist.
- Grant/revoke RPCs are service-role-only and require the acting user ID. That actor must already hold an active platform-owner grant; each operation records the actor and a mandatory reason in the audit trail.
- Bootstrap the first owner only through a separately reviewed control-plane operation that inserts both the initial grant and its audit row. The migration intentionally does not nominate or auto-promote anyone.
- The last active `platform_owner` grant cannot be revoked.
- No role is auto-granted by this migration. Initial owner provisioning is a separate, reviewed control-plane action; until it occurs, every permission check fails closed.
- Do not expose the grant tables to browser clients or promote the broad legacy admin gate into a sensitive permission.

## Adoption boundary

The permission primitive and sensitive RPC adoption are separate, explicit changes. The private vulnerability-report queue migration defines `riverways_list_security_reports`, `riverways_list_security_report_assignees`, `riverways_update_security_report`, and `riverways_security_report_history`; these require `security.reports.read` or `security.reports.manage` and retain no direct browser table access. Its public submission Edge Function writes through the service-role client and returns an opaque receipt. The queue and submission route are code-only until the migration, function, and UI are independently verified and deployed. Other sensitive console RPCs must be inventoried and migrated to the narrowest permission in focused reviewed slices; do not treat the broad `is_riverways_admin()` check as sufficient.

## Verification still required

Disposable PostgreSQL replay and negative tests must prove: tenant owner/admin denied; ordinary authenticated user denied; broad River Ways allowlist member without a platform grant denied; all six roles receive only mapped permissions; revoked grants stop working; grant/revoke calls reject authenticated clients; last-owner revocation is rejected; audit history is written; and the private report queue denies users without security permissions. The report-intake edge route also needs an end-to-end staging submission, confirmed recipient notification, and abuse-control verification. No production migration or deployment is authorized by these PRs.
