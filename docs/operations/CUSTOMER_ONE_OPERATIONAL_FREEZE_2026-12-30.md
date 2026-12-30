# Customer One Operational Freeze — 2026-12-30

**Repository:** River-Ways/fabric  
**Baseline:** integration `6f7149b113d1a1338ffde9f28a1324813161fcfb`  
**Production Supabase:** `kgsgqvatyleetyquffya` (eu-north-1, ACTIVE_HEALTHY)  
**Release posture:** production NO-GO until the acceptance path below is proven twice with fresh disposable identities.

## 1. Frozen day-one customer path

1. Visitor signs up with email/password.
2. Customer verifies email and signs in.
3. Owner creates one business workspace and completes minimum required business setup.
4. Owner creates a staff invitation and assigns the least-privilege role required for the work. For the full contact → deal → invoice workflow, the current RBAC matrix requires the invited operator to be a **manager** (not the base `staff` role); owner/admin can issue that invitation.
5. Owner shares the generated invitation link (the current People UI copies it to the clipboard; it does not send an email itself). The invited operator accepts it, completes email verification if required, and signs in.
6. Owner and invited operator can access only the business they belong to, with role-appropriate permissions.
7. The invited manager creates a contact.
8. The invited manager creates a deal linked to that contact.
9. The invited manager raises an invoice linked to the customer/deal as supported by the current data model.
10. Owner and staff can sign out and sign back in without losing or corrupting membership state.

**Payment collection is excluded from this freeze** unless Customer One explicitly confirms it is required on day one. Invoice creation is required; collecting money is not.

## 2. Acceptance evidence

- Run the full path twice on production using two fresh, disposable test businesses and distinct owner/staff identities. Do not reuse or mutate existing customer/E2E accounts.
- Record timestamps, user/business test identifiers (non-secret), route, operation, response, created-record IDs and screenshots/log evidence.
- Verify owner and staff permissions separately.
- Prove cross-tenant isolation with two disposable businesses: Business A cannot read, modify, or enumerate Business B contacts, deals, invoices, staff, invites or invoice items; and vice versa.
- Prove role restrictions for invite management, contact/deal mutation and invoice creation.
- Confirm all failed operations show a clear user-facing error and no false-success navigation.
- Confirm no test leaves persistent customer data; clean up only the disposable test fixtures through an approved, scoped cleanup path.
- A production write test requires explicit user approval and a verified backup/recovery point first. Until then, run catalog, permission and non-mutating HTTP probes only.

## 3. Freeze boundaries

### In scope
- Signup, email verification, login, session restoration and membership resolution.
- Business creation and owner membership.
- Staff invite, acceptance, role assignment and staff login.
- Tenant isolation and role-based authorization.
- CRM contact creation and deal creation.
- Invoice creation and invoice-item handling.
- Only the loading, empty, retry and error states required by these screens.
- The minimal Ops Console lead handoff check required before Ads are re-enabled.

### Out of scope — record in `LATER.md`
- Payment collection, subscriptions, refunds and payment provider UX (unless day-one need is confirmed).
- Advanced finance, payroll, HR, projects, procurement, inventory and reporting.
- AI/Sarah, agent, intelligence, marketplace and optional integrations.
- SEO expansion, marketing redesign and Ads Gate work unrelated to lead handoff.
- Mobile app packaging, advanced localization and nonessential UI polish.

Do not delete or disable existing routes blindly. Hide only a feature that is proven unfinished or broken and is not needed by this path, using the existing feature/route gating mechanism. Preserve data and access controls.

## 4. Production probe findings (read-only, 2026-12-30)

| Probe | Live result | Classification |
|---|---|---|
| `get_current_staff()` | Exists; SECURITY DEFINER; `authenticated` EXECUTE granted; function filters by `auth.uid()` and active staff | August permission failure not reproduced |
| `get_current_membership()` (current AuthContext dependency) | Exists; SECURITY DEFINER; `authenticated` EXECUTE granted; returns current user's staff membership and active state | Present; still requires real-session proof |
| `staff_self_update` policy | Exists and authenticated has column-level UPDATE privilege on every staff column. The identity trigger blocks id/business/user reassignment; the role trigger allows any owner/admin caller to mutate role/member_kind | Admin-to-owner self-promotion is possible; direct `active_role` update bypasses `set_active_role()` held-role validation. Confirmed from live trigger definition + effective grants |
| Staff identity/role triggers | `staff_identity_immutability` and `staff_role_immutability` are present | Source/catalog evidence only; effective RLS write test pending |
| Auth rate-limit RPCs | `check_auth_rate_limit`, `record_auth_failure`, `reset_auth_rate_limit` exist and are service_role-only | This matches the later lockdown migration; browser access is intentionally denied to prevent arbitrary account lockouts |
| Frontend auth rate limiter | `src/lib/authSecurity.ts` contains a fail-open helper, but repository search found no callers; Login, Signup and ForgotPassword do not wire it into their submit flows | No active custom fail-open path is proven. Source says native Supabase Auth throttling is used until a trusted server-side IP-aware limiter exists. Verify live Auth rate-limit configuration; do not expose privileged RPCs to browsers |
| Staff self-update | Authenticated has UPDATE privilege on every staff column and `staff_self_update` applies to the user's own row | Identity trigger blocks id/business/user reassignment; role trigger protects changes unless caller is owner/admin, but does not prevent an admin from assigning `owner`. Direct `active_role` updates also bypass the `set_active_role()` RPC's held-role validation |


| Edge functions | 39 live functions listed; all 12 names in the historical deployment plan are present | August 11-missing inventory is stale/resolved for those expected names; source-reference parity and runtime health still need path-specific probes |
| Supabase Security Advisor | Leaked-password protection disabled; 14 anon-executable SECURITY DEFINER warnings and 323 authenticated-executable SECURITY DEFINER warnings | Review functions relevant to this path; do not blanket-revoke without caller/ACL analysis |

Read-only probes did not mutate production. No production migration, Edge Function deployment, permission change, customer data write, payment, secret or DNS action was performed.

## 5. Parallel work lanes

These are independent Git branches from the same frozen baseline; they are not permission to deploy or merge automatically.

- Backend: `fix/customer-one-backend-20261230` — staff lookup/RLS/grants, auth rate-limit server path, invitation backend, contacts/deals/invoices policy and schema contracts.
- Frontend: `fix/customer-one-frontend-20261230` — signup/onboarding/invite UX, CRM contact/deal path, invoice creation path, dead buttons and visible errors only on the frozen path.
- Tester: `test/customer-one-journey-20261230` — owner/staff E2E, tenant-isolation adversarial tests, role tests, clean fixtures and proof artifacts.
- Freeze/control: `docs/customer-one-freeze-20261230` — this document and `LATER.md`.

No external Claude Code session was launched from ChatGPT. The three work lanes are established as isolated Git branches for execution/review; do not claim that parallel Claude sessions are running.

## 6. Merge and release controls

- Reproduce each blocker before changing code.
- Fix only the frozen path; log unrelated issues in `LATER.md`.
- Merge one branch at a time, selectively, after review.
- Each candidate must pass type-check, production build, migration/contract checks, and the full path tests on its exact SHA.
- No production migration or deployment without explicit approval.
- Before any approved production migration, verify a recent recoverable database backup/PITR point and record the recovery plan.
- Stop feature additions at the end of the workday. Human phone walkthrough with fresh accounts follows only after technical gates are green.
- Ads remain paused until lead capture is verified in the Ops Console.

## 7. Current blockers, worst first

1. **P0 — staff role/active-persona self-elevation remains possible through broad self-update:** authenticated can update all staff columns; `staff_self_update` permits own-row updates. `staff_identity_immutability` blocks `business_id`/`user_id` changes, but `staff_role_immutability` allows any owner/admin to change roles and does not stop an admin assigning `owner`; direct `active_role` updates bypass `set_active_role()` validation. Add forward-only server-side guards and adversarial tests; preserve legitimate owner/admin management and profile edits.
2. **P0 — owner and staff invitation path not yet witnessed in production:** source and live invite policies exist; need a fresh invite/accept/sign-in session with role proof, expiry/revocation checks and clear email delivery outcome.
3. **P0 — CRM and invoice path not yet witnessed in production:** live tables and tenant policies exist; verify create/read/update and invoice-item integrity as owner and staff.
4. **P0 — tenant isolation not yet re-proven on current production schema:** inspect catalog policy definitions now; still need two-business adversarial read/write tests and negative tests for guessed IDs.
5. **P1 — verify native Supabase Auth rate-limit configuration:** the custom browser helper is unused and its privileged RPC grants are intentionally locked down. Verify actual live Auth endpoint limits and email quotas in project Auth config; do not re-grant RPCs to browsers or add a second limiter without a trusted server-side design.
6. **P1 — leaked-password protection disabled:** enable through approved Auth configuration path and verify signup/password update behavior; this is security hardening, not a reason to weaken password validation.
7. **P1 — refresh edge deployment parity evidence:** the old 11-missing report is stale; all 12 historical expected names are now present. Compare current source references and probe only functions called by the frozen path; no blanket deployment.

## 8. Status vocabulary

DISCOVERED → GAP CONFIRMED → IN PROGRESS → IMPLEMENTED → VERIFIED → INTEGRATED → INDEPENDENTLY VALIDATED → CERTIFIED → RELEASED.

A source change is not a verification. A passing old SHA is not a passing new SHA. A deployment listing is not a witnessed user journey.
