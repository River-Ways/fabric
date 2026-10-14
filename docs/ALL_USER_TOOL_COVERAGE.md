# Avenize All-User Tool Coverage: Implementation Workstream

**Status:** Initial repository-grounded baseline; implementation and runtime verification still required.
**Branch:** `feat/all-user-experience-coverage`
**Base commit inspected:** `59305f8e6adb25e985d557852eb9e64278853c27`
**Purpose:** Make Avenize useful to every authorised person in a business, not only its owner, without duplicating existing systems or weakening tenant security.

## What the repository already has

This is not a greenfield build. The following foundations are present in the current source:

- Core roles in `src/lib/permissions.ts`: `owner`, `admin`, `manager`, `team_lead`, `staff`.
- Business-configurable functional roles and tool visibility through `functional_roles`, `functional_role_tools`, `staff_functional_roles`, `src/pages/RoleSettings.tsx`, and `src/lib/useToolAccess.ts`.
- A personal-experience architecture described in `docs/domains/PERSONAL_EXPERIENCE.md`, including `my_context()`, active/secondary roles, assignments, reporting structure, workspace selection, pinned items, goals, and a “My Avenize / My Day” home surface.
- Existing modules and routes for CRM, tasks, projects, finance, accounting, inventory, People/HR, reports, approvals, meetings, knowledge, tickets, campaigns, chat, and a client portal.
- Reports already query real deals, invoices and tasks in `src/pages/Reports.tsx`.

Presence in source does **not** prove the entire journey is functional in production. Verify implementation, route gating, data access, empty/error states, and actual user journeys before marking anything complete.

## User groups to cover

1. Business owner / founder
2. Executive / organisation leader
3. Business administrator
4. Department manager
5. Team lead
6. Individual employee / contributor
7. HR / people operations
8. Finance / accountant
9. Sales / marketing / customer-facing team
10. Project / operations / delivery team
11. Consultant / vendor / partner / expert
12. Client / customer portal user

One person may hold multiple responsibilities. A role or workspace preference changes presentation, never security authority.

## Tool-by-role requirements matrix

Legend: **Core** = primary workflow; **Scoped** = only the records/actions allowed by membership, assignment, responsibility and policy; **Summary** = aggregated/approved visibility; **N/A by default** = do not grant automatically.

| Tool / capability | Owner / executive | Admin | Manager / lead | Employee | Specialist | External / client |
|---|---|---|---|---|---|---|
| My Day / home | Business priorities | Operational queues | Team priorities | Assigned work | Function priorities | Shared work only |
| Reports / analytics | Business-wide authorised summaries | Operational summaries | Team/department scope | Personal scope where appropriate | Function-specific scope | Shared report only |
| CRM / customers | Portfolio overview | Configured operations | Assigned/team pipeline | Assigned records | Sales/support/marketing scope | Explicitly shared records |
| Tasks / projects | Portfolio and risks | Configure/coordinate | Assign, unblock, review | Execute assigned work | Assigned/function work | Explicit assignments |
| Finance / accounting | Authorised overview and approvals | Only if separately authorised | Approved budgets/expenses | Submit own expenses; limited personal records | Finance ledger/reconciliation | N/A by default |
| HR / people | Appropriate workforce summaries | Only if HR/payroll authority granted | Direct-report data and authorised approvals | Own profile, attendance, leave | HR or payroll scope | N/A by default |
| Approvals | Escalations/authorised approvals | Configured authority | Assigned approval queue | Submit and track own requests | Function-specific queue | Explicit requests only |
| Documents / knowledge | Business-authorised | Manage within authority | Team scope | Accessible shared/team docs | Function scope | Explicitly shared only |
| Chat / notifications | Relevant alerts | Operational alerts | Team/responsibility alerts | Assigned/relevant alerts | Function alerts | Shared thread only |
| Settings / roles / audit | Owner-controlled governance | Delegated admin scope | N/A by default | N/A | Limited if explicitly authorised | N/A |
| API / integrations / automation | Business oversight | Explicit technical authority | Scoped if approved | N/A by default | Explicit function scope | N/A by default |

This matrix is a product target, not a statement that all current access rules match it. Confirm legal, operational and company-specific exceptions before changing grants.

## High-priority implementation sequence

### P0 — prove the current security and report scope before UI changes

1. Trace `src/pages/Reports.tsx`, route wrappers in `src/App.tsx`, `RequireModule`, `useToolAccess`, core permission helpers, and the relevant Supabase RLS policies.
2. Determine whether manager, team lead, staff, functional-role users and external users can access data outside their intended scope through Reports, exports, drill-downs or direct route access.
3. Test owner, manager, team lead, staff, HR/finance specialist and cross-business negative cases. Do not infer safety from a hidden navigation item.
4. If report queries need scoped views, implement the scope using authoritative server/database policy or vetted scoped queries. Do not use client-only filters as a security boundary.
5. Ensure query failures display unavailable/error states, never fabricated zeroes.

### P1 — turn the existing personal-experience foundation into a proven user journey

1. Trace `my_context()` and the existing personal-experience implementation to the home route and navigation.
2. Verify that the first screen gives each role useful priorities without duplicating records or creating a second permission system.
3. Confirm users with multiple roles receive the union of permitted tools while each action still checks its underlying authority.
4. Verify a returning invited employee lands in their own workspace, not an owner-only experience or onboarding loop.
5. Check mobile layouts and plain-language empty states for each critical role.

### P2 — verify the complete business workflows

- Employee: invite/join → view assigned work → update task/time → submit request → see status.
- Manager: view team → assign work → review progress → approve/reject an assigned request → see team report.
- HR: access authorised people records → process leave/attendance workflow → produce scoped report.
- Finance: view permitted transactions → process invoices/expenses → reconcile totals → export only authorised data.
- Sales: work assigned leads/deals → update stages → follow customer activity → see permitted pipeline report.
- Owner/executive: inspect business summary → drill into permitted records → follow risk/decision actions.
- External collaborator/client: open only explicitly shared records and complete the allowed action.

For each workflow, verify persisted effects, error handling, tenant isolation, and permission-denied behaviour.

## Required acceptance criteria

- Every intended user group has a documented working primary journey.
- Every tool has explicit view/create/edit/approve/export/manage expectations by role.
- Route visibility, action controls, server-side checks and RLS agree; UI hiding alone is never treated as authorization.
- A user cannot read or mutate another business's data or out-of-scope sensitive records.
- Reports are based on real source records, explain the selected date range, and reconcile against permitted underlying records.
- Multiple roles are supported without duplicate identities or permission escalation.
- Invitations, acceptance, deactivation and role changes take effect safely.
- Existing owner flows, billing, authentication, design constitution, localisation and Cloudflare deployment are not regressed.
- Test fixtures are isolated and negative controls prove that security tests detect a deliberately reintroduced defect.
- No feature is marked done without code evidence and a passing relevant verification.

## Change discipline

Use the repository's established inspect → implement → verify → review → merge → continue process. Keep this work on a dedicated branch and submit reviewable PRs. Do not deploy production or merge unverified changes merely to meet a time target. No new paid dependencies. Do not copy third-party source code without licence and compatibility review.

## Reference projects for requirements discovery only

- ERPNext: https://github.com/frappe/erpnext
- Twenty: https://github.com/twentyhq/twenty
- Odoo: https://github.com/odoo/odoo
- Plane: https://github.com/makeplane/plane
- Frappe HR: https://github.com/frappe/hrms

Use these to identify missing workflows, not to replace Avenize's existing React/TypeScript + Supabase + Cloudflare architecture.
