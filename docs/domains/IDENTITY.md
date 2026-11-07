# DOMAIN: IDENTITY

**Purpose:** authenticate users and prove who they are, securely, without ever
destroying a valid session.

**Responsibilities:** signup, login (password/OAuth/passkey), logout, password
recovery, email verification, native Supabase Auth MFA (TOTP/AAL2), session persistence,
and membership resolution.

**Entities:** auth.users (Supabase), auth.mfa_factors (native factors), staff (membership),
webauthn_credentials / webauthn_challenges / webauthn_audit_log, auth_rate_limits,
security_audit_log. The legacy user_mfa table is retired and client-locked.

**States:** MembershipState = loading | anonymous | member | onboarding_required |
deactivated | error (AuthContext is the ONLY membership authority — Login/Onboarding
defer to it; a failed onboarding never destroys a session).

**User flows:** signup → verify → onboarding; login → (MFA challenge) → membership
route; expired session → /login?redirect=<original> → back to the same page;
passkey login (discoverable credentials, counter-monotonic clone detection).

**Permissions:** only explicitly token-gated workflows are public. The browser must
never create, reset or lock another account's rate-limit record using a caller-supplied
email and lockout threshold. Browser clients cannot write security-audit events;
log_security_event is service-role-only, and client-callable lockout RPCs are revoked.

**Database:** zzz_auth_protocol_repair.sql contains historical auth helpers;
zzzzzzzzzzzzzz_auth_rate_limit_rpc_lockdown.sql revokes client execution and makes
the pre-auth check read-only. The webauthn registry stores public key + counter only.

**APIs:** Supabase Auth client; webauthn Edge Function; create_business_and_owner
(onboarding boundary). Login/signup/password reset rely on Supabase Auth's native
throttling until a trusted server-side limiter is implemented; the custom public
email-keyed limiter is not a security boundary.

**Events:** auth.sign_in / auth.sign_out → platform_activity_events.

**Notifications:** security-critical email templates (security alert) via the email
subsystem.

**Analytics:** onboarding_conversion (abandonment = auth.users minus staff — a FACT,
not tab-close inference).

**AI interaction:** none direct.

**Failure states:** Supabase Auth throttling/provider unavailability → show a safe
retry message. Do not fail open on a client-writable account lockout check.
Staff fetch failure → retry with backoff, membership 'error' state with retry-in-place
(never logout); MFA unavailable → honest message.

**Recovery:** account recovery is owned by Supabase Auth; orphaned-membership
reconciliation is described in LIVE_DB_APPLY_RUNBOOK.md.

**Accessibility:** labeled inputs, keyboard-complete flows, focus on errors,
WCAG 2.2 AA contrast.

**Performance:** membership fetch is a single staff read with monotonic fetchId
discarding stale fetches; no waterfall.

**Tests:** authProtocol Vitest suite; session-persistence 7-scenario audit; final database test asserts lockout RPCs are not executable by clients and the pre-auth check cannot write a lockout itself.

**Definition of Done:** all 7 session scenarios verified; MFA gate enforced;
lockout proven; onboarding never bricks an existing user.
