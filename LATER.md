# LATER — Avenize work outside the Customer One path

**Freeze:** 2026-12-30  
**Rule:** Do not expand the Customer One release scope. Fix only issues that block the frozen journey or its tenant/security guarantees. Keep everything else here until the path is certified.

## Customer One path in scope

Owner signs up → creates business → invites manager → manager signs in → creates contact → creates linked deal → raises invoice.

Payment is excluded from day one. Production entitlements show a free-plan team limit of three, sufficient for owner + manager + base-staff negative-control account. No checkout or payment provider is required for this path.

## Deferred work

1. **Ads Gate / marketing conversion**
   - Keep paid ads paused until lead capture reaches the Ops Console and conversion evidence is trustworthy.
   - Meta CAPI has no confirmed caller; server-side conversion wiring, consent/deduplication and independent Ads Gate certification remain separate work.
   - Re-run the full Ads Gate only after Customer One is stable.

2. **Payments and subscriptions**
   - Paystack/Paddle signatures, idempotency, entitlement synchronization, real transaction evidence, refunds and reconciliation.
   - Do not add payment to Customer One unless a verified day-one requirement makes it necessary.

3. **AI Knowledge / MaxKB**
   - maxkb-knowledge is present in the repository manifest but absent from the live Edge Function inventory.
   - Repository search found no current frontend consumer. Treat as optional and out of Customer One scope; do not deploy it just to clear inventory drift.

4. **Legacy deployed Edge Functions**
   - Live-only functions with no matching source in this repository: process-crm-activity, send-welcome-email, refresh-deal-risk, refresh-deal-follow-through.
   - These are known legacy deployment exceptions. No current frontend consumer was found. Do not delete or redeploy them without ownership and source-recovery review.

5. **Authentication rate-limit helper cleanup**
   - Production contains check_auth_rate_limit, record_auth_failure, reset_auth_rate_limit, consume_auth_rate_limit and check_edge_rate_limit; they are service-role-only as intended.
   - get_current_staff and get_staff_roles are executable by authenticated, not anon.
   - src/lib/authSecurity.ts still exports client-side fail-open wrappers for check_auth_rate_limit and record_auth_failure, but current Login/Signup source has no callers; only logSecurityEvent is used. Remove or clearly deprecate these dead wrappers in a separate cleanup. Do not grant browser execution to service-only rate-limit functions.

6. **Other modules and broad platform hardening**
   - Tasks, calendar, projects, HR, finance beyond invoice creation, communications, analytics, AI agents, knowledge, automation and other module routes.
   - Broad RLS review for announcements, audit logs, expenses, leave, analytics and other non-Customer-One tables.
   - Full security-definer inventory, Supabase Security Advisor remediation and password-protection policy.
   - General route/accessibility cleanup and unfinished module navigation.

7. **Deployment and certification**
   - Vercel Preview is constrained by the current Hobby build-rate limit. Keep the Free/Hobby plan; do not upgrade.
   - No production migration, deploy, DNS change, payment or customer-data operation without the required approval and backup.
   - The guarded production E2E script is not to be run until explicit approval is given. It creates disposable accounts and businesses and deletes only those it created.

## Release discipline

- Do not expose a feature in the Customer One navigation if it is known to be broken or unfinished. Hide only confirmed broken items; do not mass-hide unrelated modules without evidence.
- Every deferred item needs a named owner, cause, and acceptance test when it is brought back into scope.
- Customer One release remains NO-GO until the frozen path passes twice on production, tenant isolation holds, errors are clear, and the human phone walkthrough is complete.
