# Platform Admin RPC Permission Inventory

**Status:** Source-level inventory; not a production verification or authorization certification.  
**Base:** Current source on the platform-adminship governance branch.  
**Purpose:** Map the existing River Ways control plane before changing authorization.

## Findings

### Current authorization shape

- The route `/riverways-admin` runs an authenticated UI gate via `isRiverwaysAdmin()`.
- `isRiverwaysAdmin()` calls `public.is_riverways_admin()` and fails closed in the frontend when the RPC errors.
- The SQL allowlist `public.riverways_admins` is RLS-enabled with a client-deny policy; its membership gate compares the authenticated user's email to the allowlist.
- The current console presents 12 tabs under one broad River Ways admin screen: Live Activity, Accounts, Users, Organizations, AI Activity, Billing, Payments, Security, Errors, Self-Healing, Analytics, and System Governance.
- The current account-management UI assigns operational labels including `owner`, `admin`, `manager`, `sales`, `marketing`, `finance`, `operations`, and `viewer`.
- The account-management migration explicitly states `riverways_account_types` is a label and is not a permission grant. It is therefore unsafe to treat the dropdown as the platform role system.

## Current gate inventory

| Surface / RPC family | Source evidence | Existing gate indicated by source | Target permission (proposed) | Status |
|---|---|---|---|---|
| Console route and overview | `src/pages/RiverwaysAdmin.tsx`, `src/lib/riverwaysAdmin.ts`, `20260821000000_riverways_admin.sql` | `is_riverways_admin()` | `platform.console.read` plus section-specific permissions | Broad gate confirmed in source |
| Account listing | `riverways_admin_list_accounts(text)` | `is_riverways_admin()` | `platform.accounts.read` | Broad gate confirmed in source |
| Account-type assignment | `riverways_assign_account_type(uuid,text)` | `is_riverways_admin()` | `platform.accounts.label` (not role grant) | Broad gate confirmed in source |
| Activity feed / global search | `docs/domains/ADMIN.md`; event architecture | Described as River Ways-gated | `platform.activity.read` / scoped search permissions | Verify each SQL definition and payload |
| User and organization drill-down | `docs/domains/ADMIN.md` | Described as River Ways-gated | `platform.users.read`, `platform.organizations.read`; sensitive drill-down separately authorized | Verify each SQL definition and audit behavior |
| AI activity | `docs/domains/ADMIN.md` | Described as River Ways-gated; metadata-only stated | `platform.ai_activity.read` | Verify data shape and no content leakage |
| Billing activity | `docs/domains/ADMIN.md` | Described as River Ways-gated | `platform.billing.read` | Verify scope and any write operations separately |
| Payment investigation | `src/pages/RiverwaysAdmin.tsx`, `src/lib/paymentInvestigation.ts` | Source comment says server-side River Ways gate | `platform.payments.investigate`; refund/write permissions separate | Verify all underlying RPCs |
| Security center / reports | `docs/domains/ADMIN.md` | Described as River Ways-gated | `platform.security.read`, `platform.security.reports.manage` | Verify intake/store and per-action gates |
| Error center | `docs/domains/ADMIN.md` | Described as River Ways-gated | `platform.errors.read` | Verify each SQL definition |
| Self-healing / repair | `docs/domains/ADMIN.md` | Described as River Ways-gated | `platform.integrity.read`; repair requires a separate elevated permission and approval | High-risk; verify before modifying |
| Platform analytics | `docs/domains/ADMIN.md` | Described as River Ways-gated | `platform.analytics.read` | Verify aggregation and data minimization |
| System governance | `src/pages/RiverwaysAdmin.tsx` | UI rendered under same broad authorization branch | Read permission separate from governance mutation permissions | Inventory component actions and RPCs before assigning grants |

The target permission names above are proposals, not existing database grants.

## Critical design decision

Do not replace the existing gate abruptly. Introduce a capability-check function alongside it, inventory every privileged RPC and endpoint, then migrate in small batches. The old allowlist can temporarily remain a coarse admission boundary while new capability grants are added and verified. A platform account label must never grant a capability.

## Required next source audit

1. Enumerate actual SQL function definitions and grants for every RPC called by the 12 console tabs.
2. Identify every write-capable operation (account assignment, payment operations, self-healing/repair, governance changes, incident updates).
3. Verify every reader returns no sensitive payload to unauthorized callers and every writer rejects unauthorized direct RPC calls.
4. Map each function to a named capability and role set; document exceptions.
5. Add SQL tests for anonymous, tenant owner/admin, unrelated platform operator, revoked grant, and unauthorized write attempts.
6. Only after the matrix is complete, propose the schema and migration. Do not apply it to production before backup/reconciliation and release prerequisites are met.

## Non-claims

This inventory does not prove that migrations are deployed, that all SQL definitions were inspected, or that production access is correctly configured. It does not authorize a production change, deployment, merge, or opening of the ads gate.
