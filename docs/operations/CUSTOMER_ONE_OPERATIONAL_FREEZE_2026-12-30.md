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
| Staff identity/role triggers | `staff_identity_immutability` and `staff_role_immutability` are present | Identity reassignment is blocked; role trigger is insufficient for admin→owner and active_role bypass cases |
| CRM/invoice role enforcement | Contacts/deals policies are tenant-only; `create_invoice` checks active membership but not business role | Current DB permits writes that the UI RBAC matrix says base staff should not perform; align policies/RPC with role matrix |
| CRM/invoice relationship | CRM created deals from copied contact text without setting `deals.contact_id`; `create_invoice` has no `p_deal_id` input although `invoices.deal_id` references `deals.id` | Frontend correction is in draft PR #1216; same-business server enforcement and invoice deal-link support remain open |
| Auth rate-limit RPCs | `check_auth_rate_limit`, `record_auth_failure`, `reset_auth_rate_limit` exist and are service_role-only | This matches the later lockdown migration; browser access is intentionally denied to prevent arbitrary account lockouts |
| Frontend auth rate limiter | `src/lib/authSecurity.ts` contains a fail-open helper, but repository search found no callers; Login, Signup and ForgotPassword do not wire it into their submit flows | No active custom fail-open path is proven. Source says native Supabase Auth throttling is used until a trusted server-side IP-aware limiter exists. Verify live Auth rate-limit configuration; do not expose privileged RPCs to browsers |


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

1. **P0 — staff role/active-persona self-elevation:** the admin can promote themselves to `owner`, and a staff user can write `active_role='owner'`. Add forward-only server-side guards and regression tests; preserve legitimate owner/admin management and role switching through the validated RPC.
2. **P0 — CRM/invoice authorization and relationship integrity do not match the path:** contacts/deals RLS is tenant-only and `create_invoice` checks membership but not role; CRM did not set `deals.contact_id`, and the invoice RPC does not accept `p_deal_id`. Enforce manager+ create/edit contacts/deals/invoices, keep base staff view-only, preserve owner/admin delete, enforce same-business contact/deal links, and make invoice creation persist its deal link.
3. **P0 — owner-to-manager invitation path not yet witnessed:** `create_invite` is active and the invite link is copied for manual sharing; the app does not send invitation email itself. Verify owner creates a manager invite, shares link, manager verifies email, accepts, signs in and sees the correct workspace; test expiry/revocation.
4. **P0 — tenant isolation not yet re-proven end-to-end:** catalog policies are tenant-scoped, but two-business adversarial read/write tests and negative tests for guessed IDs remain outstanding.
5. **P1 — verify native Supabase Auth rate-limit configuration:** the custom browser helper is unused and its privileged RPC grants are intentionally locked down. Verify actual live Auth endpoint limits and email quotas in project Auth config; do not re-grant privileged RPCs to browsers.
6. **P1 — leaked-password protection warning remains in Security Advisor:** the repository's master checklist records an application-layer HIBP k-anonymity compensating control because the native setting is plan-limited; verify the current signup/password-setting/reset flows still run it. Do not claim the Advisor warning is cleared.
7. **P1 — refresh edge deployment parity evidence:** all 12 historical expected names are present in the live 39-function inventory; compare current source references and probe only functions called by the frozen path.

## 8. Status vocabulary

DISCOVERED → GAP CONFIRMED → IN PROGRESS → IMPLEMENTED → VERIFIED → INTEGRATED → INDEPENDENTLY VALIDATED → CERTIFIED → RELEASED.

A source change is not a verification. A passing old SHA is not a passing new SHA. A deployment listing is not a witnessed user journey.


## 9. Implementation status — 2026-12-30

- Freeze and `LATER.md`: draft PR #1213.
- Backend authority/RLS/relationship migration: draft PR #1222. Source-only; not applied to production or staging.
- Regression tests: draft PR #1214. CI already reproduced the admin→owner escalation on the pre-fix baseline (run `52741649086`, line 597). Further cases are queued against the backend migration.
- Frontend: draft PR #1216. Type Check passed on earlier frontend head `6dac3e08`; latest head adds the same migration file for clean replay. The deal selector, invoice deal selector, role validation and user-facing error guards are implemented on branch, not yet certified.
- The same migration file is temporarily copied into PRs #1214 and #1216 for CI validation only. PR #1222 is the single source-of-truth migration and must merge first; dependent branches are to be merged one at a time after their exact-head checks pass.
- Vercel Preview remains blocked by Hobby build-rate limit. Cloudflare Preview is disabled/skipped. No preview or production release is claimed.
- Production remains read-only and NO-GO. No fresh account has been created, no customer data written, and no production migration or deployment performed.
