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
- Grant/revoke RPCs are service-role-only. The `riverways-platform-role` Edge Function verifies the bearer token with Supabase Auth, checks `platform.governance` through a client carrying that user's JWT, and derives the actor ID from the verified Auth user (never from request JSON). The database operation independently checks the active owner grant and allowlist; each operation records the actor and a mandatory reason in the audit trail.
- The Edge Function accepts only POST, rejects browser origins outside the shared application allowlist, validates target UUID/role/reason/action, applies a 4 KiB streaming request-body cap, and returns no-store responses. Requests without an `Origin` header are still authenticated and permission-checked; origin validation is not authentication. It does not expose role tables to browser clients.
- Bootstrap the first owner only through a separately reviewed, one-time operator-controlled database operation that inserts both the initial grant and its audit row after independently verifying the user ID and allowlist entry. The migration and Edge Function intentionally do not nominate or auto-promote anyone. Follow the two-person verification and transactional SQL procedure in [the first-owner bootstrap runbook](RIVERWAYS_FIRST_OWNER_BOOTSTRAP.md); its manual SQL audit actor is explicitly labelled `bootstrap_operator`, not misrepresented as an authenticated user.
- The last active `platform_owner` grant cannot be revoked.
- No role is auto-granted by this migration. The Edge Function cannot bootstrap the first owner; initial owner provisioning remains a separate, reviewed operational action. Until it occurs, every permission check fails closed.
- Do not expose the grant tables to browser clients or promote the broad legacy admin gate into a sensitive permission.

## Adoption boundary

The permission primitive and sensitive RPC adoption are separate, explicit changes. The private vulnerability-report queue migration defines `riverways_list_security_reports`, `riverways_list_security_report_assignees`, `riverways_update_security_report`, and `riverways_security_report_history`; these require `security.reports.read` or `security.reports.manage` and retain no direct browser table access. Its public submission Edge Function writes through the service-role client and returns an opaque receipt. The queue and submission route are code-only until the migration, function, and UI are independently verified and deployed. Other sensitive console RPCs must be inventoried and migrated to the narrowest permission in focused reviewed slices; do not treat the broad `is_riverways_admin()` check as sufficient.

## Verification still required

Disposable PostgreSQL replay and negative tests must prove: tenant owner/admin denied; ordinary authenticated user denied; broad River Ways allowlist member without a platform grant denied; all six roles receive only mapped permissions; revoked grants stop working; grant/revoke calls reject authenticated clients; last-owner revocation is rejected; audit history is written; and the private report queue denies users without security permissions. The report-intake edge route also needs an end-to-end staging submission, confirmed recipient notification, and abuse-control verification. No production migration or deployment is authorized by these PRs.


## Legacy RPC inventory — migration status

The following inventory distinguishes the RPCs migrated in this candidate from the remaining legacy surfaces. It is based on the repository migration ledger; a disposable-database `pg_proc` comparison is still required before certification.

| RPC family | Functions | Current treatment |
|---|---|---|
| Activity feed | `riverways_activity_feed` | Migrated in `20261116146000` to `platform.activity.read`; result limit capped at 200 and actor-email filter bounded. |
| Organization activity | `riverways_org_activity` | Migrated in `20261116146000` to `platform.org_activity.read`. |
| Self-healing / integrity | `riverways_self_healing` | Migrated in `20261116146000` to `platform.integrity.read`. |
| User activity | `riverways_user_activity` | Migrated in `20261116147000` to owner-only `platform.user_activity.read`. |
| Global search | `riverways_global_search` | Migrated in `20261116147000` to owner-only `platform.global_search.read`; query length capped at 120. |
| AI activity | `riverways_ai_activity` | Migrated in `20261116145000` to `platform.ai_activity.read`; duration parsing and row limit bounded. |
| Platform analytics | `riverways_platform_analytics` | Migrated in `20261116144000` to `platform.operations.read`; aggregate output only. |
| Error reader | `riverways_error_center` | Migrated in `20261116140000` to `platform.errors.read`. |
| Security reader | `riverways_security_center` | Migrated in `20261116140000` to `security.audit.read`; unmeasured RLS/isolation counters are represented as null. |
| Billing reader | `riverways_billing_activity` | Migrated in `20261116143000` to `finance.operations`. |
| Account administration | `riverways_admin_list_accounts`, `riverways_assign_account_type` | Migrated in `20261116141000`; separate `platform.accounts.read` and `platform.accounts.manage` permissions. |
| Payment investigation | `riverways_payment_investigation` | Migrated in `20261116142000` to `finance.operations`; lookup horizon and search inputs bounded. |
| Payment closeout | `payment_closeout_report` | Migrated in `20261116148000` to `finance.operations`; history capped at 365 days and malformed numeric metadata guarded. |
| Pending manual payment requests | `pending_payment_requests` | Migrated in `20261116148000` to read-only `finance.operations`. |
| Manual payment confirmation | `confirm_plan_payment` | Migrated in `20261116149000` to `finance.payment.confirm`; retains row lock, atomic writes and confirmer/timestamp audit fields. Runtime authorization and payment invariants still require database tests. |
| Governance control plane | `log_governance_event`, `create_incident`, `transition_incident`, `incidents_feed`, `governance_overview`, `create_human_decision`, `decide_human_decision`, `decisions_feed`, `queue_autonomy_action`, `record_autonomy_attempt`, `autonomy_feed`, `record_audit`, `search_audit`, `publish_compliance_report`, `governance_self_health` | Guarded in `20261116150000` by owner-only `platform.governance`. |
| Account deletion | `riverways_account_deletion_queue` | Guarded in `20261116150000` by `platform.governance`; queue limit clamped to 1–200. |
| Remaining payment reporting | `payment_funnel_summary`, `attribution_revenue` | Not migrated by this candidate; retain their existing tenant/business authorization pending a separate least-privilege review. |

Other functions in those migration files (`sanitize_platform_payload`, `emit_platform_activity`, `plan_price_cents`, `request_plan_payment`, `my_payment_request`, `cancel_payment_request`, `get_plan_features`, `payment_is_e2e_test`, and deletion request/cancel functions) are not platform-admin RPCs solely because they share a migration file. Their existing caller grants and business-user contracts must remain intact.


### Migration order

1. Preserve the legacy console-entry check while the first-owner bootstrap is unresolved.
2. Migrate narrow, read-only operational RPCs only after their payloads are reviewed.
3. Migrate security and finance surfaces to their dedicated permissions.
4. Migrate writes (account labels, payment confirmation, governance decisions) in isolated changes with actor attribution and negative tests.
5. Handle account-deletion and cross-customer investigation data last, with explicit privacy purpose, audit and time-bounded access.

A repository search is not a substitute for a complete database catalog inventory. Before any migration is considered complete, compare this list against `pg_proc` on a disposable database replay and include every SECURITY DEFINER function callable by authenticated users.
