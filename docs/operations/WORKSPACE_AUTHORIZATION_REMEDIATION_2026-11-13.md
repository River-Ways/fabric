# Workspace Authorization Remediation — 2026-11-13

## Change boundary

- Repository: `akinsify00511-cpu/fabric`
- Base branch: `main`
- Exact base commit: `fd451b4a285ed78f9ecb087201a02ee438704b85`
- Base tree: `ba1a710bb08a93023801343d4499a2c8db7d9785`
- Remediation branch: `remediation/workspace-authorization-2026-11-13`
- Production database, production credentials, production migrations, deployment, merge, billing, and live payment operations: **not accessed or changed**.

## Working protocol

For each confirmed issue: reproduce from source/tests → implement on this isolated branch → add a regression and negative control → run the narrow test and required full gates → inspect exact-SHA results → request independent review → close only with evidence. A source patch is not a test pass; a queued or runnerless workflow is not a CI result. Preserve exact commit/tree provenance throughout.

## First confirmed defect: nondeterministic initial membership

### Evidence

- `src/lib/AuthContext.tsx` calls `get_current_membership()`.
- The canonical SQL resolver returns all staff membership rows for `auth.uid()`, including the effective active flag.
- The client used `rows.find(...)` without sorting or filtering by `is_active`.
- For a multi-business user, PostgreSQL row order could therefore choose a deactivated membership ahead of an active one, or choose a different initial business between otherwise identical sessions.
- `BusinessContext` uses the resolved staff row's `business_id` as its initial default. This is a UX/identity determinism defect; RLS remains the authorization authority.

### Remediation in this branch

- Added `selectCanonicalStaffIdentity`: active memberships sort ahead of inactive memberships; ties resolve by `business_id`, then staff-row `id`.
- If every membership is deactivated, the function retains one deterministic inactive row so the existing deactivated state is preserved rather than misclassifying the account as a new user.
- Added regression cases for active-vs-inactive priority, input-order independence, all-inactive behavior, malformed rows, and empty results.

### Changed files

- `src/lib/AuthContext.tsx`
- `tests/frontend/lib/authProtocol.test.ts`

### Verification status

- Source patch committed to the isolated branch.
- Regression tests added; **not yet executed** in this environment.
- Typecheck, unit suite, database suites, browser journeys, and exact-head CI: **pending**.
- Independent review: **pending**.

## Second confirmed defect: multi-business export authority truncation

### Evidence

- `supabase/migrations/zzzzzzzzzzzzzzzzzzzz_export_authorization_closure.sql` defines `export_authority_for_user(uuid)` with `LIMIT 1` and no `ORDER BY`.
- `can_export_business_data(business_id)` and `can_export_scoped_data(business_id)` filter the resolver output for the requested business.
- Therefore, a caller with multiple active direct business memberships receives only one arbitrary authority row; a legitimate owner/admin can be denied in another business they own. This is a false-denial/correctness defect, not an authorization bypass.
- The existing export test fixture covered two businesses but assigned the owner identities to only one business each, so it did not exercise one identity with multiple direct memberships.

### Remediation in this branch

- Added a new lexically-last, additive migration `zzzzzzzzzzzzzzzzzzzzzzzzzzzz_export_multi_business_authority.sql`; the original migration remains unchanged.
- The replacement resolver returns every active direct membership in deterministic `business_id, id` order.
- Preserved the existing role matrix and grants; group-level export inheritance is intentionally not introduced.
- Extended `tests/database/30_export_authorization.sql` with one owner who is directly active in both businesses and asserts authority in both.
- Wired the export authorization suite into both local and GitHub CI.

### Verification and migration governance

- Migration and regression source are committed to this isolated branch.
- PostgreSQL execution, migration replay, and negative-control execution: **not yet run**.
- The new migration is deliberately **not added to the approved convergence apply set**. It must receive migration review and a refreshed approved SHA-256 snapshot before it can be considered part of any reviewed apply set.
- No live migration or production write has occurred.

### Exact-head workflow evidence — 2026-11-13

- Exact base: `main` at `fd451b4a285ed78f9ecb087201a02ee438704b85`; base tree `ba1a710bb08a93023801343d4499a2c8db7d9785`.
- Current branch / draft PR #723 head: `c68234d0e0963bcf4d2f6d49b68b79c55100ea20`.
- Exact comparison: 37 commits ahead / 0 behind; 15 changed files; merge base remains the stated main SHA.
- GitHub created 18 PR-triggered workflow runs for this exact head. Every run completed with failure, and every associated job had **zero steps**: Cloudflare PR Preview (`43515263426`), Dependency Review (`43515263412`), Operationalization (`43515263399`), CI (`43515263403`), Capability Foundation (`43515263096`), Launch Performance (`43515263000`), CodeQL (`43515263154`), Launch Security (`43515263084`), Feature Completeness (`43515263235`), Free Adversarial Security Battery (`43515263089`), ASAL-5 (`43515263262`), Chain Verification (`43515263201`), Free Security Certification (`43515263249`), Agent Harness (`43515263190`), Schema Drift (`43515263113`), Mobile Native Build (`43515263172`), Brand Constitution (`43515263232`), and UX Tests (`43515263282`).
- The immediately preceding head (`9040893f26afa119cfb631901c14991ed254f08d`) showed the same zero-step pattern. No job produced test logs.
- This is recorded as **runner/dispatch infrastructure BLOCKED**, not code/test failures and not passes. The current candidate has no executed typecheck, unit, database, migration, browser, or security test result.
- Independent review remains pending; self-review is not accepted. The draft PR is not merged.

## Third confirmed defect: staff lifecycle RPCs use an arbitrary business role

### Evidence

- The active definitions of `deactivate_staff(uuid,text)` and `reactivate_staff(uuid)` selected an arbitrary active row for `auth.uid()` with `LIMIT 1`.
- Each function then looked up the target using the selected actor row's `business_id`.
- A multi-business operator with different roles could be denied a legitimate operation or have the wrong business role considered. The target lookup did not permit a cross-business write, but it made lifecycle authority nondeterministic and could conceal a valid target from its authorized local manager/admin.
- The existing offboarding RPC had already received a target-business-scoped correction; these two sibling lifecycle RPCs had not.

### Remediation in this branch

- Added a lexically-last additive migration `zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_staff_lifecycle_business_scope.sql`.
- Both functions now resolve the target business first, require exactly one active actor membership in that same business, lock the actor/target rows, and preserve the existing role matrix.
- Missing membership returns the same `P0002` “not found” outcome to avoid disclosing foreign-tenant staff IDs. Duplicate active actor memberships fail closed with `42501`.
- Both active flags are checked fail-closed and existing synchronization trigger behavior is preserved.
- Added `tests/database/45_staff_lifecycle_business_scope.sql` with a manager-in-B / staff-in-A positive case, deactivation/reactivation state assertions, structural guards, and a cross-business negative control.
- Wired the new suite into `scripts/verify-local-ci.sh` and `.github/workflows/ci.yml`; also wired the directly related existing offboarding-scope regression into GitHub CI.

### Verification

- Migration, SQL regression, and CI wiring read back from the branch: **SOURCE-CONFIRMED**.
- PostgreSQL execution, full migration replay, negative-control execution, and exact-head CI: **NOT RUN / BLOCKED** by the runner outage recorded above.
- This migration is not in the reviewed convergence apply set; no production or convergence-set apply is authorized by this work.

## Fourth confirmed defect: stale and unverified workspace state in the client

### Evidence

- `BusinessProvider` previously initialized `activeBusinessId` directly from `staff.business_id` before verifying the server-returned accessible-business set.
- On logout/account change, the prior account's `accessibleBusinesses` and active business could remain in context until a later request completed; the no-user branch did not clear them.
- An older in-flight request could complete after a newer identity/request and overwrite the newer workspace list.
- `useActiveBusinessId` used nullish fallback to `staff.business_id` even when the provider existed but had no verified active business, defeating fail-closed behavior after an access-RPC error.
- The accessible-business SQL `UNION` can return both direct-membership and organization-scope rows for one business; the client counted rows rather than unique business IDs, allowing duplicate switcher entries and an incorrect `canSwitch` state.

### Remediation in this branch

- The provider now exposes no active business until the server-side accessible-business RPC resolves for the current user.
- Workspace state is hidden whenever its resolved user ID does not match the current identity; account changes clear prior state and request generations prevent stale async responses from winning.
- Active selection is validated against the accessible set: saved choice, then authenticated staff default, then stable sorted fallback. If no business is verified, the selection remains null.
- Membership lookup exceptions fail closed with an explicit error state. Display-name lookup failures do not alter the server-authorized access set.
- Direct and organization-scope rows are deduplicated by business ID, preferring direct-membership role metadata. `canSwitch` counts unique business IDs.
- `useActiveBusinessId` no longer falls back to the staff default when a provider is present but has no verified selection. Storage failures do not block workspace operation.
- Added `tests/frontend/lib/businessContext.test.tsx` for deduplication, selection precedence, immediate account-switch isolation, and RPC-error fail-closed behavior.

### Verification

- Provider and regression source read back from the branch: **SOURCE-CONFIRMED**.
- Vitest, typecheck, lint, and browser execution: **NOT RUN / BLOCKED** by the zero-step runner outage. The test is included in the existing Vitest test glob.

## Fifth confirmed defect: invites and member-kind changes use an arbitrary actor business

### Evidence

- `create_invite` and `set_member_kind` selected an arbitrary active staff row for `auth.uid()` with `LIMIT 1`, then used that row's business ID for authorization.
- A multi-business owner/admin/manager could be denied a valid action in a business where they hold the required role.
- `create_invite` accepted an omitted business ID and silently defaulted to whichever active staff row the database returned first.
- `People.tsx` read the directory, pending invites, seat count, invite targets, and management affordances using `currentStaff.business_id` and the home-business role, even when the user had switched to another accessible business.

### Remediation in this branch

- Added `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_invite_and_member_kind_business_scope.sql`.
- `create_invite` now resolves the requested business first and requires exactly one active direct membership there. If no business ID is supplied, it proceeds only for a user with exactly one active membership; multi-business users must specify a business.
- `set_member_kind` derives the target business from the target row, requires exactly one active actor membership in that business, and serializes owner-kind changes on the business row so concurrent changes cannot remove the last active owner.
- Existing role restrictions, seat checks, invite expiry, duplicate-pending-invite checks, and execute grants are preserved. Null/invalid member-kind and invite-role inputs now fail closed.
- Added `tests/database/46_invite_member_kind_business_scope.sql` for explicit business selection, multi-business omitted-ID rejection, cross-business negative controls, role-escalation denial, and owner-kind serialization contract.
- Wired test 46 into local and GitHub CI.
- `People.tsx` now loads staff, functional roles, pending invites, role authority, and invite targets for `activeBusinessId`; role authority comes from `get_current_membership()` filtered to the active business.
- The People page clears workspace-specific lists/modals on business changes and ignores stale async responses. Member-kind controls are limited to active-business owner/admin roles.
- `useTeamLimit` accepts an explicit business override and no longer falls back to the home business when the active business is unverified. Frontend tests cover this behavior.

### Verification

- Migration, database regression, People page, seat-limit hook, and CI wiring read back from the branch: **SOURCE-CONFIRMED**.
- PostgreSQL execution, Vitest, typecheck, lint, migration replay, and browser journeys: **NOT RUN / BLOCKED** by the zero-step runner outage.
- The new migration is outside the reviewed convergence apply set; no production or convergence-set apply is authorized.

## Sixth confirmed defect: HR/expense approvals choose an arbitrary actor business

### Evidence

- `approve_leave_request` and `approve_expense_claim` selected the first active staff row for `auth.uid()` before reading the target request/claim.
- Both functions already checked that the target employee belonged to the selected actor business, so this was **not a cross-tenant write bypass**.
- For a user with different roles across businesses, the arbitrary first row could be from the wrong business and reject a valid approval even when the user was an owner/admin/manager in the target business.
- The approval parameter `p_approved_by` was compared against the arbitrary row, compounding the false denial.

### Remediation in this branch

- Added `zzzzzzzzzzzzzzzzzzzzzzzzzzzzz_approval_business_scope.sql`.
- Both functions now derive the business from the target leave request/expense claim and its employee row before resolving the actor.
- They require exactly one active direct actor membership in that target business, enforce the existing owner/admin/manager role matrix, and require `p_approved_by` to match that business's actor row.
- A mismatched leave-request business/employee relationship fails closed. Existing pending-state and leave-balance updates are preserved.
- Anonymous/public execution is revoked; authenticated execution remains available.
- Added `tests/database/47_approval_business_scope.sql` with a manager-in-B/staff-in-A positive case, persisted leave-balance and expense-approval assertions, and cross-business negative controls.
- Wired test 47 into local and GitHub CI.

### Verification

- Approval migration and regression source read back from the branch: **SOURCE-CONFIRMED**.
- PostgreSQL execution, migration replay, negative controls, and exact-head CI: **NOT RUN / BLOCKED** by the zero-step runner issue.

## Fifth confirmed defect family: downstream modules bypassed the active workspace

### Evidence

The first remediation pass fixed the workspace provider and People page, but a repository-wide scan found additional consumers still using `staff.business_id`. That home-business fallback bypassed the selected subsidiary for module entitlements, feature flags, usage telemetry, tool permissions, experience context, dashboard metrics, tasks, leads, reports, demand inboxes, sales orders, meetings, CRM intelligence and route error-boundary identity.

The tool-access implementation also used the home membership's role and staff ID. On errors it could grant access permissively, and the aggregate tool resolver did not consistently enforce the documented plan/role intersection.

### Remediation in this branch

- `useModuleAccess` and `useAccessibleModules` now resolve against `BusinessContext.activeBusinessId`, key results by business, and fail closed while a workspace change is unresolved.
- `useEntitlement`, `useEntitlements`, `useTeamLimit` and marketplace commercial access now resolve against the active business; entitlement transition tracking is keyed per business.
- `BrandingContext` loads and saves the selected business's branding, cancels pending debounced writes on workspace change and clears stale brand state before resolving the next tenant.
- Functional Role Settings now loads roles and approval configuration for the active business with request invalidation; the primary CRM now derives permissions and owner filters from the active-business role and staff identity.
- Payroll role checks, run lists, approvals and mutations now use the active business and active-business staff identity; stale payroll details are invalidated on workspace changes.
- Expense claims and leave management now use the active business role/staff identity; pending approvals are business-filtered, and leave balance approval updates target the employee on the request rather than the approver.
- Appraisals, recruitment, events and procurement now use active-business staff identities for reviewer/organizer/creator attribution and business-scoped data access. Recruitment and events clear or invalidate stale tenant data.
- Logistics, vendor management, service catalogues, persona intelligence and presence-policy administration now use the verified active business; presence-policy privilege checks use the active-business role.
- Organization structure, approval queues, expense claims, leave requests, performance appraisals, recruitment, events and procurement now scope data and actor identity to the active business. Leave approval updates the leave balance for the requesting employee, not the approving manager.
- Data export history is now business-filtered; export reads, full-backup invocation, signed-download checks and export records use the verified active business. The shared `getUserExports` helper now requires a business ID.
- SSO configuration, department/team administration, cash-flow reporting and quote lifecycle/invoice conversion now use active-business scope; writes include explicit business filters where supported.
- API key and webhook management now derive privilege and creator identity from the active business; list, create, toggle, update and delete paths are tenant-scoped.
- Governance and control/audit hubs now pass the verified active-business ID and staff-row ID to their tab surfaces.
- Document folders, file storage paths, uploads, signed access, rename/star/delete operations and rollback cleanup now remain within the active business; stale document/folder state is cleared on switch and post-await UI updates are rejected after a tenant switch.
- Project job-type settings now load and mutate against the active business with request invalidation.
- Audit events snapshot the active business and user when queued, so a later workspace switch cannot reattribute queued records. The fallback identity resolver accepts a business only when exactly one active membership exists.
- Sarah's native assistant, plan, execution, approval, adjudication, decision, delegation and specialist edge functions now resolve one active membership through a shared fail-closed resolver. Multi-business requests must supply the selected `business_id`; duplicate or ambiguous actor rows are denied.
- Manual automation execution now requires an unambiguous active membership, accepts an explicit business ID for multi-business users, and scopes both automation selection and run history to that business. Trusted secret-authenticated backend triggers retain their intended service execution boundary.
- Sarah's client carries the verified business through planning, execution, approval, adjudication and conversation history. The native assistant's overdue-invoice signal is explicitly business-filtered, and in-flight conversations are invalidated on workspace switches.
- `useFeatureFlag` / `useFeatureFlags` now resolve per-business flags for the verified active workspace and never fall back to the home-business ID.
- `useUsageTracking` attributes telemetry to the active business.
- `useToolAccess` and `useAccessibleTools` now resolve the current authenticated membership for the selected business, use that membership's staff-row ID and role, and fail closed on membership/entitlement/role lookup failures. Assigned functional-role tools are intersected with plan tools.
- The experience context now uses active-business role, staff-row identity, industry and headcount; its cache was moved into a cycle-free module so hooks can safely consume BusinessContext.
- Dashboard metrics, privileged digest/discovery surfaces and decision review now follow the active business and active-business role.
- Tasks now load and mutate against the active business and use the active-business staff-row ID for task ownership and review context.
- Leads, Reports, Requests and Sales Orders now follow the active business. Lead updates are explicitly business-scoped.
- Meetings, CRM Intelligence, CRM Sales OS and route error-boundary identity no longer fall back to the home business. Meeting loads invalidate stale requests, clear prior tenant data and scope meeting mutations.
- Regression assertions were added for module access, feature flags, usage telemetry, active-business tool/experience roles, dashboard/task/demand pages and meeting isolation.

### Verification

- Updated source files and regression tests read back from the branch: **SOURCE-CONFIRMED**.
- Static regression assertions are present in `tests/frontend/lib/productionCrashRegression.test.ts`; execution remains **NOT RUN** because the GitHub Actions jobs still fail before their first step.
- No typecheck, lint, Vitest, browser journey or database execution is claimed as passed.
- No production writes, migration execution, deployment, merge, billing change or live payment transaction.

## Ordered remaining work

1. Finish identity/workspace correctness: user/session changes, saved workspace restoration, stale membership revocation, group-level membership lifecycle, and deterministic requested-business selection.
2. Build an adversarial tenant matrix for direct RLS, parent-FK rows, SECURITY DEFINER RPCs, storage object paths/signed URLs, Sarah actions/approvals, exports, and background/edge execution. Test same-tenant allowed paths and cross-tenant denied paths for owner/admin/manager/team_lead/staff.
3. Reconcile all confirmed authorization defects against the canonical membership and role authority; do not introduce a second permission system.
4. Finish the remaining billing/subscription/payment-settings read paths and finance-sensitive calculations. Those surfaces remain intentionally deferred under the no-billing-changes boundary and need a separately authorized scoped-read pass.
5. Close governance, CI, Worker, and release-verification blockers.
6. Run full regression on the exact final candidate, obtain independent review, and report each item as fixed/test-confirmed, source-confirmed, blocked, or unresolved.

## Hard stop boundaries

No production writes, migrations, deployment, merge, push to `main`, billing changes, or live payment transactions without the separate explicit authorization already required by the project. Use disposable/local fixtures only. Do not claim release certification while any P0 remains open or any required evidence is blocked.


## Follow-up: target-resource RPC authorization (2026-11-14)

A deeper pass found a second class of multi-business defects: several SECURITY DEFINER functions selected an arbitrary staff row before resolving the target resource, and `list_recordings(p_meeting_id)` returned meeting media without constraining the meeting to the caller's business.

Added the late additive migration `zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_target_resource_authorization_scope.sql` and database regression `tests/database/48_target_resource_authorization_scope.sql`.

The latest pre-existing upload-path reconciliation already checked that the caller belonged to the meeting business; its remaining defect was selecting an arbitrary membership first, which denied valid multi-business use. The new definition resolves the meeting/capture business first and then checks that exact membership. The confirmed cross-tenant read was the unscoped `list_recordings(p_meeting_id)` query, which is now tenant-filtered.\n\nThe migration now resolves target business before authority for:
- `update_leave_balance`, `start_field_visit`, and `complete_field_visit`;
- `finalize_receipt_extraction`, `confirm_receipt`, and `reject_receipt`;
- `create_recording_upload_path`, `create_capture`, `finalize_recording`, `generate_recording_signed_url`, and `list_recordings`.

`list_recordings` now verifies the requested meeting's business before returning media and lists standalone captures only from the caller's active direct memberships. The global `expire_recordings` retention sweep is no longer executable by `authenticated`; it is granted to `service_role` only.

The new database regression seeds two businesses with different roles for the same identity, verifies the target-business B positive paths, and denies an A-only user access to B recordings, uploads, captures, field visits, leave balances and receipts. It also checks that receipt confirmation creates its cashflow row in B.

Evidence classification:
- Migration, test, CI wiring and local-gate wiring re-read from the remediation branch: **SOURCE-CONFIRMED**.
- Database execution, migration replay, typecheck, lint, unit tests, browser journeys and adversarial runtime execution: **NOT RUN / NOT VERIFIED**.
- Exact-head Actions runs continue to fail before runner steps or remain queued; no test pass is inferred from source inspection.
- No production migration, production write, deployment, merge, billing change or live payment transaction was performed.
