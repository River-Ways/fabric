# Avenize Platform Ownership and Adminship Governance

**Status:** Proposed target architecture; implementation and production enforcement are not certified by this document.  
**Scope:** River Ways-operated Avenize platform administration, separate from customer organization administration.  
**Change policy:** This document does not authorize production writes, database migration execution, deployment, or merging.

## 1. Governing principle

Avenize must keep two distinct authorization domains:

1. **Customer organization authority** — access to one or more customer organizations, based on that organization's membership and delegated permissions.
2. **Platform authority** — access to operate, secure, support, bill, and audit the Avenize service itself.

A customer `staff.role` value such as `owner` or `admin` MUST NOT grant platform authority. A platform role MUST NOT silently grant unrestricted access to private customer business content.

River Ways is the parent-company context for the people operating the Avenize platform; it is not a substitute for a customer tenant and must not be confused with a customer's business owner.

## 2. Platform roles

Users may hold more than one platform role when staffing requires it, but each permission is granted separately and can be revoked independently.

| Platform role | Intended authority | Explicit exclusions |
|---|---|---|
| Platform owner | Accountable for platform governance, appointing/revoking senior platform administrators, continuity and high-impact approvals | No routine unrestricted customer-content access; no silent alteration of audit evidence |
| Platform administrator | Approved platform configuration, internal account lifecycle, service operations | Cannot self-grant platform roles or bypass approval/audit controls |
| Security administrator | Security reports, vulnerability triage, incident coordination, remediation tracking, security-control evidence | No unrelated customer-content access; incident access must be scoped and recorded |
| Customer support administrator | Support cases, account recovery workflow, customer communications | Customer-content access only when necessary, authorized, time-limited, and audited |
| Platform finance administrator | Avenize subscription revenue, invoices, payment reconciliation, approved refunds and billing operations | No access to unrelated business data or security secrets |
| Auditor/compliance reviewer | Read-only review of access grants, approvals, incidents, controls and audit evidence | No routine write, privilege-grant, or evidence-deletion authority |

These roles describe a target permission model, not a claim that every role is currently implemented.

## 3. Customer organization roles remain separate

Customer organization roles include the business owner, shared organization administrators, billing administrators, managers/team leads, staff and limited external collaborators.

- A customer organization may have multiple administrators.
- The organization owner remains accountable for ownership transfer and recovery.
- Billing authority is separately delegable. The subscription payer is not automatically the organization owner and does not automatically gain access to every business function.
- One person may hold multiple customer roles, but the underlying permissions remain distinct.
- A person who is a customer administrator must not become a platform administrator by virtue of that customer role.

## 4. Platform authorization requirements

1. **Server-side source of truth:** platform privileges are stored and verified by protected database/backend logic. Frontend route guards are presentation controls, not the security boundary.
2. **Dedicated grants:** model platform role assignments separately from `staff.role`, `member_kind`, `account_type`, and customer functional roles. Existing `riverways_account_types` is documented in its migration as an operational label that does not itself grant tenant permissions; do not repurpose it as an authorization grant without an explicit reviewed migration.
3. **Fail closed:** absent, invalid, revoked, or unreadable grants deny access. Authorization errors never fall back to a customer owner/admin role.
4. **Least privilege:** every privileged reader/writer RPC and edge/backend endpoint independently checks the appropriate platform permission.
5. **Controlled grants:** platform role grants and revocations require authorized actors, validated role names, protection against removing the last eligible platform owner, and a recovery process.
6. **Audit trail:** record actor, target, action, timestamp, reason/ticket, result and correlation ID. Never log credentials, tokens, secrets, or vulnerability report contents into general activity payloads.
7. **High-risk actions:** require re-authentication/MFA where supported, explicit confirmation, and a second approver for defined high-impact operations when feasible.
8. **Break-glass:** emergency access is time-bound, alerted, reason-coded and reviewed after use.
9. **Privacy-preserving operations:** support, security, finance and platform operations see only the minimum customer data required for the approved task.
10. **Independent audit:** audit reviewers can read relevant records but cannot silently edit or delete the evidence they review.

## 5. Role capability matrix

| Capability | Owner | Platform admin | Security admin | Support admin | Finance admin | Auditor |
|---|---:|---:|---:|---:|---:|---:|
| Approve platform-wide governance | Yes | No by default | Security scope | No | Finance scope | Review only |
| Grant/revoke platform roles | Yes, controlled | No by default | No | No | No | No |
| Operate platform configuration | Approve/oversight | If granted | Security controls only | No | No | Read-only |
| Triage vulnerability reports | Oversight | No by default | Yes | No | No | Evidence review |
| Handle customer support cases | Oversight | No by default | Incident-related only | Yes | Billing case only | Evidence review |
| Process platform billing | Oversight | No by default | No | No | Yes, within limits | Read-only |
| Read general audit evidence | Authorized scope | Operational scope | Security scope | Support scope | Finance scope | Yes |
| Delete or rewrite audit evidence | No routine permission | No routine permission | No routine permission | No | No | No |

Owner status must not silently bypass authorization, privacy boundaries, or audit logging.

## 6. Existing repository evidence and open questions

The initial source inspection found:

- `src/lib/permissions.ts` defines customer roles `owner`, `admin`, `manager`, `team_lead`, and `staff`.
- `src/App.tsx` exposes `/riverways-admin` behind authentication and a comment identifying `is_riverways_admin()` as the final authority.
- `src/lib/riverwaysAdmin.ts` calls the server-side `is_riverways_admin()` RPC and fails closed in the UI when the RPC errors.
- `src/pages/RiverwaysAdminAccounts.tsx` offers platform account-type labels such as `owner`, `admin`, `manager`, `finance`, and `viewer`.
- `supabase/migrations/20260821160000_riverways_account_management.sql` describes `riverways_account_types` as an operational label, explicitly not a tenant permission. It gates account list/assignment RPCs with `is_riverways_admin()` and emits a permission-change activity event.

These observations show an existing platform control plane, but do not prove production deployment, full RPC coverage, multi-person role governance, MFA requirements, immutable audit evidence, or independent recovery controls. The account-type dropdown must not be mistaken for a complete platform RBAC model.

## 7. Implementation sequence

### Phase A — Inventory and prove current enforcement
- Enumerate platform allowlist/grant tables, role-check functions, all platform RPCs, edge functions and UI routes.
- Trace who can grant/revoke the current River Ways allowlist and how it is recovered.
- Confirm every privileged reader and writer fails closed for anonymous users, ordinary customer owners/admins, and unrelated platform roles.
- Review audit-event coverage and whether privilege changes can be altered or deleted.
- Check deployed migration state before proposing any migration.

### Phase B — Introduce explicit platform permissions
- Define a constrained platform-role/grant model distinct from customer membership and account-type labels.
- Add server-side permission checks and least-privilege RPC/endpoint gates.
- Implement controlled grant/revoke flows, last-owner protection, MFA/re-authentication requirements where available, and audit events.
- Preserve existing authorized operators through a reviewed, explicit migration plan; never infer platform access from email-domain, customer role, or account label alone.

### Phase C — Map admin console to permissions
- Show only the tabs/actions permitted to the current platform operator.
- Add dedicated security-report queue, support workflow, finance scope and auditor read-only views where appropriate.
- Ensure direct RPC calls are denied even when a user bypasses the UI.
- Keep customer organization administration within the customer workspace and clearly label platform administration as a separate control plane.

### Phase D — Verify before production
- Unit/contract tests for role mapping and least privilege.
- Database tests for anonymous denial, tenant-owner denial, platform-role boundaries, unauthorized grant/revoke, last-owner protection, and audit logging.
- Negative tests for IDOR, cross-tenant reads, customer-content overreach, and privilege escalation.
- Verify current migrations, backup/restore readiness, deployment plan, rollback path and production evidence before any release.
- No production migration or deployment until prerequisites and owner approval are explicit.

## 8. Acceptance criteria

- Customer organization roles cannot grant platform authority.
- Platform role grants are explicit, constrained, revocable and server-enforced.
- Each platform action checks the relevant permission on the server.
- Multiple authorized platform operators can share operational responsibility without shared credentials.
- Removal or loss of one operator does not strand the platform; owner recovery is tested.
- Sensitive access and role changes are attributable and auditable.
- Auditors cannot modify the evidence under review.
- Customer data access is purpose-limited and logged.
- Automated positive and negative tests pass on the proposed change.
- Production status is reported as unverified until live evidence confirms it.

## 9. Non-goals

This specification does not grant anyone a platform role, change live authorization, alter production data, deploy code, or declare Avenize launch/ads readiness. It is a reviewed target for implementation through a separate, tested pull request.
