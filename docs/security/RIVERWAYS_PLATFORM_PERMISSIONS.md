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

The SQL permission function is the source of truth. Unknown permission keys return false. `platform.errors.read` and `platform.accounts.read` are limited to `platform_owner` and `platform_admin`; neither is included in auditor or support access.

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


## Legacy RPC inventory — verified against the pre-permission migration ledger

The following functions were found in the existing migration definitions and still use the broad `is_riverways_admin()` gate. This is an inventory, not a claim that they have already been migrated.

| RPC family | Functions | Target permission / interim treatment |
|---|---|---|
| Activity feed | `riverways_activity_feed` | **Migrated in `20261116146000`** to `platform.activity.read` (platform owner/admin); raw event payloads and actor identifiers remain restricted, with result limit capped at 200. |\n| Organization activity | `riverways_org_activity` | **Migrated in `20261116146000`** to `platform.org_activity.read` (platform owner/admin); member count and recent actor identifiers are not exposed to auditors/support. |\n| Self-healing / integrity | `riverways_self_healing` | **Migrated in `20261116146000`** to `platform.integrity.read` (platform owner/admin); repair errors and statuses remain restricted. |\n| User activity | `riverways_user_activity` | **Migrated in `20261116147000`** to `platform.user_activity.read` (platform owner only); actor email lookup is length-bounded. |\n| Global search | `riverways_global_search` | **Migrated in `20261116147000`** to `platform.global_search.read` (platform owner only); query length is capped at 120 characters because search spans auth users, organizations, event payloads, incidents and RPC metadata. |\n| AI activity | `riverways_ai_activity` | **Migrated in `20261116145000`** to `platform.ai_activity.read` (platform owner/admin); numeric duration parsing and result limits are hardened because the feed includes actor email identifiers. |\n| Platform analytics | `riverways_platform_analytics` | **Migrated in `20261116144000`** to `platform.operations.read`; returns aggregate adoption and usage counts, not raw user or event payloads. |\n| Error reader | `riverways_error_center` | **Migrated in `20261116140000`** to new `platform.errors.read` (platform owner/admin only); error messages can contain tenant identifiers and require narrower access than general operations/auditor read. |
| Security readers | `riverways_security_center` | **Migrated in `20261116140000`** to `security.audit.read`; returns aggregate security counters and a 25-event metadata stream. |\n| Billing reader | `riverways_billing_activity` | **Migrated in `20261116143000`** to `finance.operations` (platform owner/finance admin); returns subscription plan/status aggregates and recent business subscription metadata. |
| Account administration | `riverways_admin_list_accounts`, `riverways_assign_account_type` | **Migrated in `20261116141000`**: directory read requires `platform.accounts.read` (platform owner/admin); label assignment requires `platform.accounts.manage`. Account labels remain operational metadata, never authorization. |
| Payment operations | `pending_payment_requests`, `confirm_plan_payment` | `finance.operations`; confirm idempotency, amount/plan invariants and actor audit before migration. |
| Payment investigation | `riverways_payment_investigation` | **Migrated in `20261116142000`** to `finance.operations` (platform owner/finance admin); lookup horizon capped at 365 days and lookup strings length-bounded. |\n| Payment closeout report | `payment_closeout_report` | **Migrated in `20261116148000`** to `finance.operations`; history capped at 365 days and malformed amount metadata no longer causes bigint-cast failure. |\n| Pending manual payment requests | `pending_payment_requests` | **Migrated in `20261116148000`** to `finance.operations`; read-only request queue. Confirmation remains separate and unmigrated pending actor/audit/idempotency review. |
| Manual payment confirmation | `confirm_plan_payment` | **Migrated in `20261116149000`** to `finance.payment.confirm` (platform owner/finance admin); retains row lock, atomic subscription/payment writes and `confirmed_by`/`confirmed_at` audit fields, with bounded reference validation. |\n| Payment reporting | `payment_funnel_summary`, `attribution_revenue`, `payment_closeout_report` | `finance.operations`; restrict output to finance need-to-know before migration. |
| Governance control plane | `log_governance_event`, `create_incident`, `transition_incident`, `incidents_feed`, `governance_overview`, `create_human_decision`, `decide_human_decision`, `decisions_feed`, `queue_autonomy_action`, `record_autonomy_attempt`, `autonomy_feed`, `record_audit`, `search_audit`, `publish_compliance_report`, `governance_self_health` | **Enforced in `20261116150000`** through the shared `_governance_guard()` using `platform.governance` (platform owner only); applies consistently to the governance RPC family. |
| Account deletion | `riverways_account_deletion_queue` | **Enforced in `20261116150000`** using `platform.governance` (platform owner only); queue limit is clamped to 1–200. Requester cancellation remains self-service and unchanged. |

Other functions in those files (`sanitize_platform_payload`, `emit_platform_activity`, `plan_price_cents`, `request_plan_payment`, `my_payment_request`, `cancel_payment_request`, `get_plan_features`, `payment_is_e2e_test`, and deletion request/cancel functions) are not classified as platform-admin RPCs solely because they share a migration file. Their caller grants and business-user contracts must remain intact.

### Migration order

1. Preserve the legacy console-entry check while the first-owner bootstrap is unresolved.
2. Migrate narrow, read-only operational RPCs only after their payloads are reviewed.
3. Migrate security and finance surfaces to their dedicated permissions.
4. Migrate writes (account labels, payment confirmation, governance decisions) in isolated changes with actor attribution and negative tests.
5. Handle account-deletion and cross-customer investigation data last, with explicit privacy purpose, audit and time-bounded access.

A repository search is not a substitute for a complete database catalog inventory. Before any migration is considered complete, compare this list against `pg_proc` on a disposable database replay and include every SECURITY DEFINER function callable by authenticated users.
