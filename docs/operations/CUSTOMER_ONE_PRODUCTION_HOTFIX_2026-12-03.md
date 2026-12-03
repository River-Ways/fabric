# Customer One production security hotfix — 2026-12-03

## Status

**Applied and independently read-back verified** against the production Supabase database.

This hotfix closes two live authorization weaknesses found during the Customer One readiness review. It changes database permissions and policies only; it does not alter customer rows, subscription values, payment records, or secrets.

## Business profile and billing authority

Before the hotfix, authenticated users had database-level UPDATE privileges on protected business columns, including:

- `plan`
- `subscription_tier`
- `plan_expires_at`
- `billing_cycle`
- `organization_id`

The `businesses_own_update` policy also allowed a broader business-membership scope than intended.

Applied the checked-in `20261203260000_business_update_authority_closure.sql` logic, followed by the final `customer_one_business_profile_update_authority.sql` reconciliation so later blanket grants cannot restore protected column privileges.

Read-back verification:

| Capability | Verified result |
|---|---|
| Authenticated update of business name | Allowed |
| Authenticated update of base currency | Allowed |
| Authenticated update of plan | Denied |
| Authenticated update of subscription tier | Denied |
| Authenticated update of plan expiry | Denied |
| Authenticated update of billing cycle | Denied |
| Authenticated update of organization ID | Denied |
| Business UPDATE policy roles | `authenticated` |
| Business UPDATE policy predicate | Owner, admin or manager membership |
| `USING` and `WITH CHECK` | Both enforce the same role/business boundary |

## Staff membership identity immutability

Applied `20261203220000_staff_tenant_identity_immutability.sql` to production.

Read-back verification:

- `public.prevent_staff_identity_transfer()` exists.
- `staff_identity_immutability` is installed as a BEFORE UPDATE trigger on `public.staff` for `id`, `business_id` and `user_id`.
- The existing `staff_role_immutability` trigger and `public.enforce_staff_role_immutability()` are present; role/member-kind changes remain owner/admin-controlled.
- Staff profile fields remain editable under the existing self-update policy, while membership identity and tenant reassignment are blocked.

## Core module role-policy closure

Applied `customer_one_core_module_role_authority.sql` to production.

Legacy permissive policies were OR-combined with stricter role-specific policies, making manager/owner restrictions ineffective on some core modules.

Read-back verification:

- Clients: removed the broad same-business ALL policy; the manager/admin DELETE policy is now effective.
- Projects: removed the broad same-business ALL policy; the manager/admin DELETE policy is now effective.
- Tasks: removed the duplicate PUBLIC ALL policy; dedicated authenticated same-business CRUD policies remain.
- Branding: removed broad same-business write access; all authenticated business members retain SELECT, while owner/manager roles retain ALL management access.
- Business feature overrides: removed duplicate PUBLIC policies; authenticated owner/admin management and business-member SELECT policies remain.

## Secondary-role self-escalation closure

Applied `customer_one_staff_secondary_role_authority.sql` to production.

Before the change, `staff_secondary_roles_self` allowed a staff member to write secondary-role rows for their own staff record. The table's CHECK constraint explicitly allowed `owner`, `admin` and `manager`, so this was a privilege-escalation path.

Read-back verification:

- `staff_secondary_roles_self` no longer exists.
- `staff_secondary_roles_business_admin` is now scoped to `authenticated`.
- The remaining policy requires the caller to be an owner/admin in the same business as the target staff record.
- Existing role values remain constrained by the table CHECK constraint.

## Tenant business-ID immutability

Applied `20261203230000_tenant_business_id_immutability.sql` to the production database.

The migration installs `public.prevent_business_id_transfer()` and a `BEFORE UPDATE OF business_id` trigger on every eligible table in its explicit tenant-scoped set.

Read-back verification:

- Guard function exists.
- All 15 eligible tables have the expected immutability trigger installed.
- Ordinary record fields remain editable; only tenant reassignment is blocked for browser roles.
- Trusted service-role and direct database maintenance paths retain their controlled bypass.

## Transactional email queue authority

Applied the final `customer_one_email_queue_authority.sql` reconciliation.

Read-back verification for `public.queue_email(uuid,text,text,jsonb,uuid)`:

| Role | EXECUTE |
|---|---|
| `anon` | Denied |
| `authenticated` | Denied |
| `service_role` | Allowed |

The queue and its trigger callers are owned by `postgres` and remain SECURITY DEFINER, so existing database-trigger delivery paths retain owner execution. Browser clients must use the owner-scoped welcome RPC introduced by the Customer One migration set rather than the generic recipient/template queue.

## Execution and migration-history handling

The seven idempotent SQL migrations were executed directly through the connected Supabase SQL interface in this order:

1. `20261203260000_business_update_authority_closure.sql`
2. `customer_one_business_profile_update_authority.sql`
3. `customer_one_email_queue_authority.sql`
4. `20261203230000_tenant_business_id_immutability.sql`
5. `20261203220000_staff_tenant_identity_immutability.sql`
6. `customer_one_staff_secondary_role_authority.sql`
7. `customer_one_core_module_role_authority.sql`

They were applied directly to close the live exposure without advancing migration history out of order. The checked-in migration files remain the canonical release record and will re-run idempotently when the complete migration sequence is deployed. The production migration ledger was not manually advanced.

## Remaining release requirements

This hotfix does **not** certify the entire application or Customer One onboarding. Still required:

- Complete route-by-route authorization and tenant-isolation certification.
- Full migration/CI closeout and independent review.
- Transactional email secret configuration and real delivery verification.
- Production signup, email verification, workspace provisioning and first-workflow test.
- Final release go/no-go.

No production deployment, merge, payment or customer-data write was performed as part of this hotfix.
