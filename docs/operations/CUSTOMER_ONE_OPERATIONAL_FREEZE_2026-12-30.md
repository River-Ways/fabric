# Customer One Operational Freeze — 2026-12-30

**Repository:** River-Ways/fabric  
**Baseline:** integration `6f7149b113d1a1338ffde9f28a1324813161fcfb`  
**Production Supabase:** `kgsgqvatyleetyquffya` (eu-north-1, ACTIVE_HEALTHY)  
**Release posture:** production NO-GO until the acceptance path below is proven twice with fresh disposable identities.

## 1. Frozen day-one customer path

1. Visitor signs up with email/password.
2. Customer verifies email and signs in.
3. Owner creates one business workspace and completes minimum required business setup.
4. Owner invites one staff member and assigns the intended role.
5. Staff receives the invitation, accepts it, and signs in.
6. Owner and staff can access only the business they belong to, with role-appropriate permissions.
7. Owner or authorized staff creates a contact.
8. Owner or authorized staff creates a deal linked to that contact.
9. Owner or authorized staff raises an invoice linked to the customer/deal as supported by the current data model.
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
| `staff_self_update` policy | Exists and is broad for a user's own row; separate BEFORE UPDATE triggers reject staff identity/business reassignment and unauthorized role/member-kind changes | Defense exists, but broad self-update policy needs least-privilege review and adversarial proof |
| Staff identity/role triggers | `staff_identity_immutability` and `staff_role_immutability` are present | Source/catalog evidence only; effective RLS write test pending |
| Auth rate-limit RPCs | `check_auth_rate_limit`, `record_auth_failure`, `reset_auth_rate_limit` exist but EXECUTE is service_role-only | RPCs are not callable by browser roles |
| Frontend auth rate limiter | `src/lib/authSecurity.ts` contains direct browser RPC calls and `FAIL_OPEN`, but repository search found no callers; Login, Signup and ForgotPassword do not currently wire the helper into their submit flows | Auth rate limiting is not active on the frozen path; if wired as-is it would fail open. Backend lane must provide a bounded server-side path, then frontend lane must connect it and tests must prove it |

| Edge functions | 39 live functions listed; the 12 functions in the historical edge deployment plan are present | August missing-function inventory is stale; compare current source references before declaring full parity |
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

1. **P0 — auth rate limiting is not wired into the live customer path:** Login, Signup and ForgotPassword do not call the `authSecurity.ts` helpers. Those helpers call service-role-only RPCs and return `FAIL_OPEN` on errors, so simply wiring them into the browser would still bypass the limit. Build a bounded server-side pre-auth endpoint; bind identifier and trusted client IP safely, validate action/bounds, protect reset behind a verified session, and prove lockout/reset plus endpoint abuse resistance. Do not grant privileged RPC access to browsers.
2. **P0 — live staff self-update policy is broader than necessary:** triggers protect business/user identity and role/member-kind changes, but the policy still allows broad updates to the caller's own row. Replace with narrowly scoped column grants/RPCs or equivalent server-enforced update contract; prove self-deactivation/privilege changes are denied and legitimate profile edits work.
3. **P0 — owner and staff invitation path not yet witnessed in production:** source and live invite policies exist; need a fresh invite/accept/sign-in session with role proof, expiry/revocation checks and clear email delivery outcome.
4. **P0 — CRM and invoice path not yet witnessed in production:** live tables and tenant policies exist; verify create/read/update and invoice-item integrity as owner and staff.
5. **P0 — tenant isolation not yet re-proven on current production schema:** inspect catalog policy definitions now; still need two-business adversarial read/write tests and negative tests for guessed IDs.
6. **P1 — password breach protection disabled:** enable through approved Auth configuration path and verify signup/password update behavior; this is security hardening, not a reason to weaken password validation.
7. **P1 — edge deployment evidence is stale:** historical 11-missing report is contradicted by current live inventory. Refresh expected source inventory and probe only functions actually called by the frozen path; no blanket deployment.

## 8. Status vocabulary

DISCOVERED → GAP CONFIRMED → IN PROGRESS → IMPLEMENTED → VERIFIED → INTEGRATED → INDEPENDENTLY VALIDATED → CERTIFIED → RELEASED.

A source change is not a verification. A passing old SHA is not a passing new SHA. A deployment listing is not a witnessed user journey.
