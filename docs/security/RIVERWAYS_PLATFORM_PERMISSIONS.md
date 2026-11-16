# River Ways platform permission boundary

## Why this exists

The legacy `is_riverways_admin()` function is a broad console-entry check. It is not a responsibility-specific authorization decision. Customer-business roles and `riverways_account_types` are not platform permissions and must never be used as substitutes.

## Roles and permission map

| Platform role | Permissions |
|---|---|
| `platform_owner` | Governance, operations, account administration, security reports, security audit, support cases, finance operations, platform audit |
| `platform_admin` | Operations read, account management, support cases |
| `security_admin` | Security report read/manage and security audit read |
| `support_operator` | Support case read |
| `finance_admin` | Finance operations |
| `auditor` | Operations read, security audit read, platform audit read |

The SQL permission function is the source of truth. Unknown permission keys return false.

## Provisioning and recovery

- Grants are attached to `auth.users.id`, not email strings, tenant roles, or account labels.
- A target must already be in the explicit River Ways operator allowlist.
- Grant/revoke RPCs are service-role-only and require the acting user ID. That actor must already hold an active platform-owner grant; each operation records the actor and a mandatory reason in the audit trail.
- Bootstrap the first owner only through a separately reviewed control-plane operation that inserts both the initial grant and its audit row. The migration intentionally does not nominate or auto-promote anyone.
- The last active `platform_owner` grant cannot be revoked.
- No role is auto-granted by this migration. Initial owner provisioning is a separate, reviewed control-plane action; until it occurs, every permission check fails closed.
- Do not expose the grant tables to browser clients or promote the broad legacy admin gate into a sensitive permission.

## Adoption boundary

This migration establishes the permission primitive. It does not silently change existing console RPCs. Each sensitive RPC must be inventoried and migrated to the narrowest permission in a separate reviewed slice. The vulnerability-report queue must use `security.reports.read` / `security.reports.manage`; it must not rely on `is_riverways_admin()` alone.

## Verification still required

Disposable PostgreSQL replay and negative tests must prove: tenant owner/admin denied; ordinary authenticated user denied; broad River Ways allowlist member without a platform grant denied; each role receives only mapped permissions; revoked grants stop working; grant/revoke calls reject authenticated clients; last-owner revocation is rejected; audit history is written. No production migration or deployment is authorized by this PR.
